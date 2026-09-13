import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../sync_exception.dart';
import 'cloud_provider.dart';

// ============ WebDavProvider（开发文档 §8 / §9 / §19） ============
//
// 与 S3Provider 完全平等：实现同一个 CloudProvider 接口，
// 远端目录结构也完全一致（manifest.json / data/*.json / devices/*.json），
// 因此切换同步服务不会导致数据结构改变。
//
// 支持的服务器：Nextcloud / ownCloud / 群晖 WebDAV / Apache mod_dav /
//              坚果云 / Box / 以及任意标准 WebDAV 实现。

class WebDavConfig {
  /// 例如 https://dav.jianguoyun.com/dav 或 https://cloud.example.com/remote.php/dav/files/user
  final String serverUrl;

  final String username;

  /// 密码只存放于 flutter_secure_storage，绝不明文落 SharedPreferences（§15）
  final String password;

  /// 远端目录，例如 /mc_pixel_todo
  final String basePath;

  const WebDavConfig({
    this.serverUrl = '',
    this.username = '',
    this.password = '',
    this.basePath = '/mc_pixel_todo',
  });

  bool get isConfigured => serverUrl.trim().isNotEmpty;

  /// 持久化：不含密码（§39）
  Map<String, dynamic> toJson() => {
        'serverUrl': serverUrl,
        'username': username,
        'basePath': basePath,
      };

  factory WebDavConfig.fromJson(Map<String, dynamic> j) => WebDavConfig(
        serverUrl: j['serverUrl'] as String? ?? '',
        username: j['username'] as String? ?? '',
        basePath: j['basePath'] as String? ?? '/mc_pixel_todo',
      );

  WebDavConfig copyWith({
    String? serverUrl,
    String? username,
    String? password,
    String? basePath,
  }) =>
      WebDavConfig(
        serverUrl: serverUrl ?? this.serverUrl,
        username: username ?? this.username,
        password: password ?? this.password,
        basePath: basePath ?? this.basePath,
      );

  String get identity =>
      'webdav|${_normalizeServerUrl(serverUrl)}|${normalizeBasePath(basePath)}';

  static String _normalizeServerUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    if (!s.contains('://')) s = 'https://$s';
    return s.replaceAll(RegExp(r'/+$'), '');
  }

  String get debugDescription =>
      'serverUrl=$serverUrl basePath=$basePath user=$username';
}

class WebDavProvider implements CloudProvider {
  WebDavConfig _config;
  final http.Client _client;
  final bool _ownClient;

  static const Duration _timeout = Duration(seconds: 30);

  /// 已经确认存在的远端目录，避免重复 MKCOL
  final Set<String> _knownDirs = {};

  WebDavProvider({required WebDavConfig config, http.Client? client})
      : _config = config,
        _client = client ?? http.Client(),
        _ownClient = client == null;

  void updateConfig(WebDavConfig config) {
    _config = config;
    _knownDirs.clear();
  }

  WebDavConfig get config => _config;

  @override
  String get providerName => 'WebDAV（${_config.serverUrl}）';

  // ---------- URL / 认证 ----------

  Uri get _serverUri => Uri.parse(WebDavConfig._normalizeServerUrl(_config.serverUrl));

  String get _basePath => normalizeBasePath(_config.basePath);

  List<String> get _basePathSegments =>
      _basePath.split('/').where((s) => s.isNotEmpty).toList();

  String get _authorization => 'Basic '
      '${base64Encode(utf8.encode('${_config.username}:${_config.password}'))}';

  String _remotePath(String objectKey) {
    final key = objectKey.startsWith('/') ? objectKey.substring(1) : objectKey;
    return '$_basePath$key';
  }

  /// 服务地址里可能自带路径前缀（Nextcloud 的 /remote.php/dav/files/xxx）
  String get _serverPrefixPath {
    final p = _serverUri.path;
    if (p.isEmpty || p == '/') return '';
    return p.replaceAll(RegExp(r'/+$'), '');
  }

  Uri _uriForPath(String remotePath) {
    final full = '$_serverPrefixPath/$remotePath';
    return Uri.parse(
      '${_serverUri.scheme}://${_serverUri.authority}${encodePath(full)}',
    );
  }

  Uri _uriForDir(String remoteDir) {
    final uri = _uriForPath(remoteDir);
    final s = uri.toString();
    return Uri.parse(s.endsWith('/') ? s : '$s/');
  }

  static const String _propfindBody = '<?xml version="1.0" encoding="utf-8"?>'
      '<D:propfind xmlns:D="DAV:"><D:prop>'
      '<D:resourcetype/><D:getcontentlength/><D:getlastmodified/><D:getetag/>'
      '</D:prop></D:propfind>';

  Future<http.Response> _request(
    String method,
    Uri url, {
    Map<String, String> extraHeaders = const {},
    List<int>? body,
    String? contentType,
  }) async {
    final request = http.Request(method, url);
    request.headers['authorization'] = _authorization;
    request.headers['accept'] = '*/*';
    request.headers.addAll(extraHeaders);
    if (contentType != null) request.headers['content-type'] = contentType;
    if (body != null && body.isNotEmpty) request.bodyBytes = body;

    try {
      final streamed = await _client.send(request).timeout(_timeout);
      return await http.Response.fromStream(streamed).timeout(_timeout);
    } catch (e) {
      throw SyncException.wrap(e, action: '访问 WebDAV 服务器');
    }
  }

  Never _fail(http.Response resp) {
    final detail = resp.body.trim();
    throw SyncException.fromStatus(
      resp.statusCode,
      detail: detail.isEmpty ? null : detail,
    );
  }

  void _ensureSuccess(http.Response resp, {List<int> okCodes = const []}) {
    final code = resp.statusCode;
    if (code >= 200 && code < 300) return;
    if (okCodes.contains(code)) return;
    _fail(resp);
  }

  // ---------- 目录维护 ----------

  /// 逐级创建远端目录（WebDAV 的 PUT 要求父集合已存在）
  Future<void> _ensureDirs(List<String> segments) async {
    var accumulated = '';
    for (final seg in segments) {
      accumulated = '$accumulated/$seg';
      if (_knownDirs.contains(accumulated)) continue;

      final resp = await _request('MKCOL', _uriForDir(accumulated));
      final code = resp.statusCode;
      if (code == 201 || code == 200 || code == 405) {
        // 201 创建成功 / 405 已存在（部分服务器如此返回）
        _knownDirs.add(accumulated);
        continue;
      }
      if (code == 401) _fail(resp);
      if (code == 403) {
        throw const PermissionException('没有写入权限，无法创建远端目录。');
      }
      // 409/其他：探测一次是否其实已存在
      final probe = await _request('PROPFIND', _uriForDir(accumulated),
          extraHeaders: const {'depth': '0'}, body: _bodyBytes(_propfindBody));
      if (probe.statusCode == 207) {
        _knownDirs.add(accumulated);
        continue;
      }
      _fail(resp);
    }
  }

  Future<void> _ensureParentDirs(String remotePath) async {
    final parts = remotePath.split('/')..removeLast();
    await _ensureDirs(parts.where((s) => s.isNotEmpty).toList());
  }

  static List<int> _bodyBytes(String s) => utf8.encode(s);

  // ---------- PROPFIND 响应解析 ----------

  List<_DavEntry> _parseMultiStatus(List<int> xmlBytes) {
    final XmlDocument doc;
    try {
      doc = XmlDocument.parse(utf8.decode(xmlBytes, allowMalformed: true));
    } catch (e) {
      throw SerializationException('WebDAV 目录响应解析失败。', cause: e);
    }

    final entries = <_DavEntry>[];
    for (final response in _findAll(doc, 'response')) {
      final href = _firstText(response, 'href');
      if (href.isEmpty) continue;

      var path = href;
      try {
        final parsed = Uri.parse(href);
        path = parsed.hasScheme ? parsed.path : href.split('?').first;
      } catch (_) {
        // 保持原样
      }
      path = _safeDecode(path);

      // 相对 basePath 的对象键
      var relative = path;
      if (_serverPrefixPath.isNotEmpty && relative.startsWith(_serverPrefixPath)) {
        relative = relative.substring(_serverPrefixPath.length);
      }
      relative = relative.replaceAll(RegExp(r'^/+'), '');
      if (_basePath.isNotEmpty && relative.startsWith(_basePath)) {
        relative = relative.substring(_basePath.length);
      }
      relative = relative.replaceAll(RegExp(r'/+$'), '');

      final isCollection = _findAll(response, 'collection').isNotEmpty;
      entries.add(_DavEntry(
        objectKey: relative,
        isCollection: isCollection,
        size: int.tryParse(_firstText(response, 'getcontentlength')) ?? 0,
        modifiedAt: parseHttpDate(_firstText(response, 'getlastmodified')),
        etag: normalizeEtag(_firstText(response, 'getetag')),
      ));
    }

    // 避免未使用参数告警，同时保留签名以备将来做 -RequestUri 校验
    return entries;
  }

  static String _safeDecode(String s) {
    try {
      return Uri.decodeComponent(s);
    } catch (_) {
      return s;
    }
  }

  // ---------- CloudProvider 实现 ----------

  @override
  Future<void> upload(
    String objectKey,
    List<int> data, {
    String? contentType,
  }) async {
    final rel = _remotePath(objectKey);
    await _ensureParentDirs(rel);
    final resp = await _request(
      'PUT',
      _uriForPath(rel),
      body: data,
      contentType: contentType ?? 'application/octet-stream',
    );
    if (resp.statusCode == 409) {
      // 父目录缺失（部分服务器延迟生效），补建后重试一次
      await _ensureParentDirs(rel);
      final retry = await _request(
        'PUT',
        _uriForPath(rel),
        body: data,
        contentType: contentType ?? 'application/octet-stream',
      );
      _ensureSuccess(retry);
      return;
    }
    _ensureSuccess(resp);
  }

  @override
  Future<List<int>?> download(String objectKey) async {
    final resp = await _request('GET', _uriForPath(_remotePath(objectKey)));
    if (resp.statusCode == 404) return null;
    _ensureSuccess(resp);
    return resp.bodyBytes;
  }

  @override
  Future<void> delete(String objectKey) async {
    final resp = await _request('DELETE', _uriForPath(_remotePath(objectKey)));
    if (resp.statusCode == 404) return;
    _ensureSuccess(resp);
  }

  @override
  Future<RemoteFile?> stat(String objectKey) async {
    final rel = _remotePath(objectKey);
    final resp = await _request(
      'PROPFIND',
      _uriForPath(rel),
      extraHeaders: const {'depth': '0'},
      body: _bodyBytes(_propfindBody),
    );
    if (resp.statusCode == 404) return null;
    if (resp.statusCode == 405 || resp.statusCode == 501) {
      // 少数服务器不支持对文件 PROPFIND，退回 HEAD
      final head = await _request('HEAD', _uriForPath(rel));
      if (head.statusCode == 404) return null;
      if (head.statusCode == 405 || head.statusCode == 501) return null;
      _ensureSuccess(head);
      return RemoteFile(
        objectKey: objectKey,
        size: int.tryParse(head.headers['content-length'] ?? '') ?? 0,
        modifiedAt: parseHttpDate(head.headers['last-modified']),
        etag: normalizeEtag(head.headers['etag']),
      );
    }
    _ensureSuccess(resp, okCodes: const [207]);

    final entries = _parseMultiStatus(resp.bodyBytes);
    for (final e in entries) {
      if (e.objectKey == rel) {
        return RemoteFile(
          objectKey: objectKey,
          size: e.size,
          modifiedAt: e.modifiedAt,
          etag: e.etag,
        );
      }
    }
    final first = entries.isEmpty ? null : entries.first;
    if (first == null) return null;
    return RemoteFile(
      objectKey: objectKey,
      size: first.size,
      modifiedAt: first.modifiedAt,
      etag: first.etag,
    );
  }

  @override
  Future<bool> exists(String objectKey) async => await stat(objectKey) != null;

  @override
  Future<List<RemoteFile>> list({String? prefix}) async {
    final dir = '$_basePath${prefix ?? ''}';
    final resp = await _request(
      'PROPFIND',
      _uriForDir(dir),
      extraHeaders: const {'depth': '1'},
      body: _bodyBytes(_propfindBody),
    );
    if (resp.statusCode == 404) return const [];
    _ensureSuccess(resp, okCodes: const [207]);

    return _parseMultiStatus(resp.bodyBytes)
        .where((e) => !e.isCollection && e.objectKey.isNotEmpty)
        .map((e) => RemoteFile(
              objectKey: e.objectKey,
              size: e.size,
              modifiedAt: e.modifiedAt,
              etag: e.etag,
            ))
        .toList();
  }

  @override
  Future<bool> testConnection() async {
    if (!_config.isConfigured) {
      throw const ConfigurationException('请先填写服务器地址。');
    }

    final resp = await _request(
      'PROPFIND',
      _uriForDir(_basePath),
      extraHeaders: const {'depth': '0'},
      body: _bodyBytes(_propfindBody),
    );
    if (resp.statusCode == 207) return true;

    if (resp.statusCode == 404) {
      // 远程目录还不存在：创建一次以验证写入权限
      await _ensureDirs(_basePathSegments);
      final retry = await _request(
        'PROPFIND',
        _uriForDir(_basePath),
        extraHeaders: const {'depth': '0'},
        body: _bodyBytes(_propfindBody),
      );
      _ensureSuccess(retry, okCodes: const [207]);
      return true;
    }

    _fail(resp);
  }

  @override
  Future<void> compareAndSetManifest(
    String objectKey,
    List<int> data, {
    String? expectedEtag,
  }) async {
    final rel = _remotePath(objectKey);
    await _ensureParentDirs(rel);

    final expected = normalizeEtag(expectedEtag);
    // WebDAV 原生支持条件写：If-None-Match: * / If-Match
    final headers = <String, String>{
      if (expected.isEmpty) 'if-none-match': '*' else 'if-match': '"$expected"',
    };

    final resp = await _request(
      'PUT',
      _uriForPath(rel),
      extraHeaders: headers,
      body: data,
      contentType: 'application/json',
    );
    if (resp.statusCode == 412) {
      throw const ConflictException('远端数据已被其他设备修改，请重试同步。');
    }
    if (resp.statusCode == 409) {
      throw const ConflictException('远端父目录缺失，请重试同步。');
    }
    _ensureSuccess(resp);
  }

  @override
  Future<void> dispose() async {
    if (_ownClient) _client.close();
  }
}

class _DavEntry {
  final String objectKey;
  final bool isCollection;
  final int size;
  final DateTime? modifiedAt;
  final String? etag;

  const _DavEntry({
    required this.objectKey,
    required this.isCollection,
    required this.size,
    this.modifiedAt,
    this.etag,
  });
}

// ---------- XML 工具（按 local name 匹配，忽略命名空间前缀） ----------

Iterable<XmlElement> _findAll(XmlNode node, String localName) sync* {
  for (final child in node.children.whereType<XmlElement>()) {
    if (child.name.local == localName) yield child;
    yield* _findAll(child, localName);
  }
}

String _firstText(XmlNode node, String localName) {
  for (final el in _findAll(node, localName)) {
    return el.innerText;
  }
  return '';
}
