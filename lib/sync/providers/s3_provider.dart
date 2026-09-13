import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';

import '../credential_provider.dart';
import '../sync_exception.dart';
import 'cloud_provider.dart';

// ============ S3Provider（开发文档 §4 / §5 / §6 / §7 / §41） ============
//
// 阿里云 OSS / AWS S3 / Cloudflare R2 / MinIO 全部由这一个 Provider 处理，
// 内部不存在 `if (Alibaba) / if (AWS) / if (R2)` 这类业务分支，
// 只依赖 endpoint / region / bucket / credentials / basePath 这五项配置。
//
// 签名：自行实现 AWS Signature Version 4（HMAC-SHA256），
//   优点：纯 Dart，Android / Windows / Web 三端同一套代码；
//   做法：PUT / GET / DELETE / HEAD / LIST 全部经 _send() 统一签名，
//        不存在「部分接口未签名」的残缺实现。
//
// 寻址：按 endpoint 自动选择 path-style / virtual-hosted-style。
//   阿里云 OSS 对 path-style（https://oss-cn-hangzhou.aliyuncs.com/{bucket}/{key}）
//   会直接返回 SecondLevelDomainForbidden，必须用
//   virtual-hosted-style（https://{bucket}.oss-cn-hangzhou.aliyuncs.com/{key}）。
//   R2 / MinIO / 自建网关则更常依赖 path-style，
//   因此这里由 _useVirtualHosted 判定，而不是写死一种。

class S3Config {
  /// 例如 https://oss-cn-hangzhou.aliyuncs.com
  final String endpoint;

  /// 例如 mc-pixel-todo
  final String bucket;

  /// 例如 cn-hangzhou；留空时自动从 endpoint 推导
  final String region;

  /// 例如 mc_pixel_todo/
  final String basePath;

  /// 可选：自建 STS 临时凭证接口（§14 / §17）。
  /// 非空时优先向该地址换取临时凭证，长期 AccessKey 不再参与签名。
  final String stsEndpoint;

  /// 以下三项只在内存中流转，绝不写入 SharedPreferences / JSON / 日志（§13 / §16）
  final String accessKeyId;
  final String accessKeySecret;
  final String? sessionToken;

  const S3Config({
    this.endpoint = '',
    this.bucket = '',
    this.region = '',
    this.basePath = 'mc_pixel_todo/',
    this.stsEndpoint = '',
    this.accessKeyId = '',
    this.accessKeySecret = '',
    this.sessionToken,
  });

  bool get isConfigured =>
      endpoint.trim().isNotEmpty && bucket.trim().isNotEmpty;

  /// 是否需要长期凭证（未配置 STS 时）
  bool get hasLocalCredential =>
      accessKeyId.trim().isNotEmpty && accessKeySecret.isNotEmpty;

  /// 持久化：只写非敏感字段（§39 普通导出不得包含密钥）
  Map<String, dynamic> toJson() => {
        'endpoint': endpoint,
        'bucket': bucket,
        'region': region,
        'basePath': basePath,
        'stsEndpoint': stsEndpoint,
      };

  factory S3Config.fromJson(Map<String, dynamic> j) => S3Config(
        endpoint: j['endpoint'] as String? ?? '',
        bucket: j['bucket'] as String? ?? '',
        region: j['region'] as String? ?? '',
        basePath: j['basePath'] as String? ?? 'mc_pixel_todo/',
        stsEndpoint: j['stsEndpoint'] as String? ?? '',
      );

  S3Config copyWith({
    String? endpoint,
    String? bucket,
    String? region,
    String? basePath,
    String? stsEndpoint,
    String? accessKeyId,
    String? accessKeySecret,
    String? sessionToken,
    bool clearSessionToken = false,
  }) =>
      S3Config(
        endpoint: endpoint ?? this.endpoint,
        bucket: bucket ?? this.bucket,
        region: region ?? this.region,
        basePath: basePath ?? this.basePath,
        stsEndpoint: stsEndpoint ?? this.stsEndpoint,
        accessKeyId: accessKeyId ?? this.accessKeyId,
        accessKeySecret: accessKeySecret ?? this.accessKeySecret,
        sessionToken:
            clearSessionToken ? null : (sessionToken ?? this.sessionToken),
      );

  /// 稳定的服务标识：用于判断「是否切换了同步服务」（§28 / §29）
  String get identity =>
      's3|${_normalizeEndpoint(endpoint)}|${bucket.trim()}|'
      '${normalizeBasePath(basePath)}';

  /// 是否使用 virtual-hosted-style 寻址（https://{bucket}.host/{key}）。
  ///
  /// 阿里云 OSS 强制要求 virtual-hosted-style，对 path-style 会返回
  /// SecondLevelDomainForbidden。AWS S3 同样推荐 virtual-hosted-style。
  /// R2 / MinIO / 自建网关则通常依赖 path-style，所以按 endpoint 判断，
  /// 不写死一种寻址方式。
  bool get useVirtualHostedStyle {
    final host = Uri.tryParse(_normalizeEndpoint(endpoint))?.host ?? '';
    if (host.isEmpty) return false;
    // 阿里云 OSS：oss-cn-hangzhou.aliyuncs.com / bucket.oss-cn-hangzhou.aliyuncs.com
    if (host.endsWith('.aliyuncs.com')) return true;
    // AWS S3：s3.ap-northeast-1.amazonaws.com / s3.amazonaws.com
    if (host == 's3.amazonaws.com' || host.startsWith('s3.') && host.endsWith('.amazonaws.com')) {
      return true;
    }
    return false;
  }

  /// region 留空时自动推导，避免用户填错导致签名被拒
  String get effectiveRegion {
    final explicit = region.trim();
    if (explicit.isNotEmpty) return explicit;

    final host = Uri.tryParse(_normalizeEndpoint(endpoint))?.host ?? '';
    // oss-cn-hangzhou.aliyuncs.com / oss-cn-hangzhou-internal.aliyuncs.com
    final oss = RegExp(r'^oss-([a-z0-9-]+?)(?:-internal)?\.aliyuncs\.com$')
        .firstMatch(host);
    if (oss != null) return oss.group(1)!;
    // s3.ap-northeast-1.amazonaws.com / s3-us-west-2.amazonaws.com
    final aws = RegExp(r's3[.-]([a-z]{2}-[a-z]+-\d+)').firstMatch(host);
    if (aws != null) return aws.group(1)!;
    return 'us-east-1';
  }

  static String _normalizeEndpoint(String raw) {
    var e = raw.trim().replaceAll(RegExp(r'/+$'), '');
    if (e.isEmpty) return '';
    if (!e.contains('://')) e = 'https://$e';
    return e;
  }

  /// 供 UI 展示的错误定位信息（不含任何密钥）
  String get debugDescription =>
      'endpoint=$endpoint bucket=$bucket region=$effectiveRegion '
      'basePath=$basePath';
}

class S3Provider implements CloudProvider {
  S3Config _config;
  final CredentialProvider _credentialProvider;
  final http.Client _client;
  final bool _ownClient;

  static const Duration _timeout = Duration(seconds: 30);

  S3Provider({
    required S3Config config,
    required CredentialProvider credentials,
    http.Client? client,
  })  : _config = config,
        _credentialProvider = credentials,
        _client = client ?? http.Client(),
        _ownClient = client == null;

  void updateConfig(S3Config config) => _config = config;

  S3Config get config => _config;

  @override
  String get providerName => 'S3 兼容对象存储（${_config.bucket}）';

  CredentialProvider get credentialProvider => _credentialProvider;

  // ---------- URL / 路径 ----------

  String get _endpoint => S3Config._normalizeEndpoint(_config.endpoint);

  Uri get _endpointUri => Uri.parse(_endpoint);

  /// 参与签名的 host。
  ///
  /// virtual-hosted-style 时，bucket 作为 host 的第一级子域
  /// （https://{bucket}.oss-cn-hangzhou.aliyuncs.com/{key}），
  /// 此时 host 必须带 bucket，否则 OSS 返回签名不匹配。
  String get _host {
    final u = _endpointUri;
    final base = u.port == 443 || u.port == 80 ? u.host : '${u.host}:${u.port}';
    if (!_config.useVirtualHostedStyle) return base;
    final bucket = _config.bucket.trim();
    if (bucket.isEmpty) return base;
    // endpoint 已经带 bucket 前缀时不再重复拼接，避免 bucket.bucket.host
    if (u.host.startsWith('$bucket.')) return base;
    return '${_bucketHostPrefix(bucket)}${u.host}'
        '${u.port == 443 || u.port == 80 ? '' : ':${u.port}'}';
  }

  static String _bucketHostPrefix(String bucket) => '$bucket.';

  /// URL 中实际使用的 host（不含端口，端口交给 scheme 默认值）
  String get _urlHost {
    final full = _host;
    final colon = full.indexOf(':');
    return colon < 0 ? full : full.substring(0, colon);
  }

  int? get _urlPort {
    final full = _host;
    final colon = full.indexOf(':');
    if (colon < 0) return null;
    return int.tryParse(full.substring(colon + 1));
  }

  /// endpoint 自带路径前缀时（如 https://example.com/s3）需要保留
  String get _endpointPrefix {
    final p = _endpointUri.path;
    return p == '/' ? '' : p.replaceAll(RegExp(r'/+$'), '');
  }

  String get _basePath => normalizeBasePath(_config.basePath);

  String get _region => _config.effectiveRegion;

  String _fullKey(String objectKey) {
    final key = objectKey.startsWith('/') ? objectKey.substring(1) : objectKey;
    return '$_basePath$key';
  }

  String _stripBasePath(String fullKey) {
    final base = _basePath;
    if (base.isNotEmpty && fullKey.startsWith(base)) {
      return fullKey.substring(base.length);
    }
    return fullKey;
  }

  /// 签名与请求共用的 canonical URI。
  ///
  /// path-style：/{bucket}/{key}
  /// virtual-hosted-style：/{key}（bucket 已在 host 中）
  String _canonicalUri(String fullKey) {
    if (_config.useVirtualHostedStyle) {
      // 列出 Bucket（fullKey 为空）时 canonical URI 必须是 "/"，
      // 而 encodePath 会丢弃空段，这里显式短路。
      if (fullKey.isEmpty) return '/';
      return encodePath('/$fullKey');
    }
    final bucket = _config.bucket.trim();
    final raw = '$_endpointPrefix/$bucket/$fullKey';
    // path-style 请求 bucket 根时必须保留结尾 '/'，否则 OSS/S3 会当成对象名
    final encoded = encodePath(raw);
    return fullKey.isEmpty && !encoded.endsWith('/') ? '$encoded/' : encoded;
  }

  Uri _buildUri(String canonicalUri, Map<String, String>? query) {
    final q = _canonicalQuery(query);
    return Uri(
      scheme: _endpointUri.scheme,
      host: _urlHost,
      port: _urlPort,
      path: canonicalUri,
      query: q.isEmpty ? null : q,
    );
  }

  static String _canonicalQuery(Map<String, String>? query) {
    if (query == null || query.isEmpty) return '';
    final keys = query.keys.toList()..sort();
    return keys
        .map((k) => '${uriEncode(k)}=${uriEncode(query[k]!)}')
        .join('&');
  }

  // ---------- AWS Signature V4 ----------

  Future<_SignedRequest> _sign(
    String method,
    String canonicalUri,
    Map<String, String>? query,
    List<int> payload, {
    Map<String, String> extraHeaders = const {},
  }) async {
    final creds = await _credentialProvider.getCredentials();
    if (!creds.isValid) {
      throw const AuthenticationException(
          '尚未配置访问凭证，请先填写 AccessKey 与 Secret。');
    }

    final now = DateTime.now().toUtc();
    final amzDate = AwsSigV4.amzTimestamp(now);

    // 只有参与签名的头才会写进请求：host / x-amz-* / if-match
    final headers = <String, String>{
      'host': _host,
      'x-amz-content-sha256': sha256Hex(payload),
      'x-amz-date': amzDate,
    };
    final token = creds.sessionToken;
    if (token != null && token.isNotEmpty) {
      headers['x-amz-security-token'] = token;
    }
    headers.addAll(extraHeaders);

    final authorization = AwsSigV4.sign(
      method: method,
      canonicalUri: canonicalUri,
      canonicalQueryString: _canonicalQuery(query),
      headers: headers,
      payload: payload,
      accessKeyId: creds.accessKeyId,
      accessKeySecret: creds.accessKeySecret,
      region: _region,
      timestamp: now,
    );

    headers.remove('host'); // host 由 HTTP 客户端按 URI 自动生成
    return _SignedRequest({'authorization': authorization, ...headers});
  }

  // ---------- 请求 ----------

  Future<http.Response> _send(
    String method,
    String fullKey, {
    Map<String, String>? query,
    List<int>? payload,
    Map<String, String> extraHeaders = const {},
    String? contentType,
  }) async {
    final body = payload ?? const <int>[];
    final path = _canonicalUri(fullKey);
    final signed = await _sign(method, path, query, body,
        extraHeaders: extraHeaders);

    final request = http.Request(method, _buildUri(path, query));
    request.headers.addAll(signed.headers);
    if (contentType != null) request.headers['content-type'] = contentType;
    if (body.isNotEmpty) request.bodyBytes = body;

    try {
      final streamed = await _client.send(request).timeout(_timeout);
      return await http.Response.fromStream(streamed).timeout(_timeout);
    } catch (e) {
      throw SyncException.wrap(e, action: '访问对象存储');
    }
  }

  Never _fail(http.Response resp) {
    final detail = _s3ErrorDetail(resp.body);
    // 寻址方式错误：与账号权限无关，必须单独提示，否则会被误判成「没有访问权限」
    if (detail.contains('SecondLevelDomainForbidden')) {
      throw ConfigurationException(
        '存储服务要求使用 virtual-hosted-style 寻址（{bucket}.域名），'
        '当前请求被判定为 path-style。请确认 Endpoint 填写的是区域域名'
        '（如 https://oss-cn-hangzhou.aliyuncs.com，而不是已带 Bucket 的域名）。',
        cause: detail,
      );
    }
    if (resp.statusCode == 400 && detail.contains('SignatureDoesNotMatch')) {
      throw AuthenticationException(
        '签名校验失败：请检查 AccessKey Secret 与 Region 是否正确。',
        cause: detail,
      );
    }
    if (resp.statusCode == 400 && detail.contains('AccessDenied')) {
      throw PermissionException('没有访问权限。', cause: detail);
    }
    if (resp.statusCode == 403 && detail.contains('InvalidAccessKeyId')) {
      throw AuthenticationException('AccessKey 无效，请检查配置。', cause: detail);
    }
    if (resp.statusCode == 403 && detail.contains('AccessDenied')) {
      throw PermissionException('没有访问权限，请检查账号权限或 Bucket 策略。',
          cause: detail);
    }
    throw SyncException.fromStatus(
      resp.statusCode,
      detail: detail.isEmpty ? null : detail,
    );
  }

  void _ensureSuccess(http.Response resp) {
    if (resp.statusCode >= 200 && resp.statusCode < 300) return;
    _fail(resp);
  }

  // ---------- CloudProvider 实现 ----------

  @override
  Future<void> upload(
    String objectKey,
    List<int> data, {
    String? contentType,
  }) async {
    final resp = await _send(
      'PUT',
      _fullKey(objectKey),
      payload: data,
      contentType: contentType ?? 'application/octet-stream',
    );
    _ensureSuccess(resp);
  }

  @override
  Future<List<int>?> download(String objectKey) async {
    final resp = await _send('GET', _fullKey(objectKey));
    if (resp.statusCode == 404) return null;
    _ensureSuccess(resp);
    return resp.bodyBytes;
  }

  @override
  Future<void> delete(String objectKey) async {
    final resp = await _send('DELETE', _fullKey(objectKey));
    if (resp.statusCode == 404) return;
    _ensureSuccess(resp);
  }

  @override
  Future<bool> exists(String objectKey) async =>
      await stat(objectKey) != null;

  @override
  Future<RemoteFile?> stat(String objectKey) async {
    final resp = await _send('HEAD', _fullKey(objectKey));
    if (resp.statusCode == 404) return null;
    if (resp.statusCode == 403) return null; // HEAD 无权限时交给后续请求报错
    _ensureSuccess(resp);
    return RemoteFile(
      objectKey: objectKey,
      size: int.tryParse(resp.headers['content-length'] ?? '') ?? 0,
      modifiedAt: parseHttpDate(resp.headers['last-modified']),
      etag: normalizeEtag(resp.headers['etag']),
    );
  }

  @override
  Future<List<RemoteFile>> list({String? prefix}) async {
    final out = <RemoteFile>[];
    var marker = '';

    for (var page = 0; page < 50; page++) {
      final query = <String, String>{
        'prefix': _fullKey(prefix ?? ''),
        'max-keys': '1000',
        if (marker.isNotEmpty) 'marker': marker,
      };
      final resp = await _send('GET', '', query: query);
      // basePath 还不存在时视为空目录
      if (resp.statusCode == 404) break;
      _ensureSuccess(resp);

      final XmlDocument doc;
      try {
        doc = XmlDocument.parse(utf8.decode(resp.bodyBytes));
      } catch (e) {
        throw SerializationException('远端列表响应解析失败。', cause: e);
      }

      var count = 0;
      var lastKey = '';
      for (final el in _findAll(doc, 'Contents')) {
        final key = _childText(el, 'Key');
        if (key.isEmpty) continue;
        count++;
        lastKey = key;
        out.add(RemoteFile(
          objectKey: _stripBasePath(key),
          size: int.tryParse(_childText(el, 'Size')) ?? 0,
          modifiedAt: DateTime.tryParse(_childText(el, 'LastModified')),
          etag: normalizeEtag(_childText(el, 'ETag')),
        ));
      }

      final truncated =
          _firstText(doc, 'IsTruncated').toLowerCase() == 'true';
      if (!truncated || count == 0) break;
      final next = _firstText(doc, 'NextMarker');
      marker = next.isNotEmpty ? next : lastKey;
    }
    return out;
  }

  @override
  Future<bool> testConnection() async {
    if (!_config.isConfigured) {
      throw const ConfigurationException('请先填写 Endpoint 与 Bucket。');
    }

    // 1) HEAD Bucket：快速区分「Bucket 不存在」与「凭证/权限问题」
    final head = await _send('HEAD', '');
    if (head.statusCode == 200) {
      // 2) 再验证 ListObjects 权限（同步实际需要的权限）
      final probe = await _send('GET', '', query: {
        'max-keys': '1',
        'prefix': _fullKey(''),
      });
      _ensureSuccess(probe);
      return true;
    }

    // 部分账号未授予 HeadBucket，退回用列表接口判断
    final fallback = await _send('GET', '',
        query: {'max-keys': '1', 'prefix': _fullKey('')});
    if (fallback.statusCode == 200) return true;

    if (fallback.statusCode == 403 || head.statusCode == 403) {
      _fail(fallback.statusCode == 403 ? fallback : head);
    }
    if (fallback.statusCode == 404 || head.statusCode == 404) {
      throw const NotFoundException('Bucket 不存在。');
    }
    _fail(fallback);
  }

  @override
  Future<void> compareAndSetManifest(
    String objectKey,
    List<int> data, {
    String? expectedEtag,
  }) async {
    // §42：S3 条件写在部分兼容服务上支持不一致，
    // 这里用「先读后写 + ETag 比对」做最佳努力实现；
    // 接口保持不变，未来 OSS/S3 全面支持 If-Match 后可无缝替换。
    final current = await stat(objectKey);
    final currentEtag = normalizeEtag(current?.etag);
    final expected = normalizeEtag(expectedEtag);

    if (expected.isEmpty) {
      if (currentEtag.isNotEmpty) {
        throw const ConflictException('远端已在其他设备上创建了同步数据，请重试。');
      }
    } else if (currentEtag != expected) {
      throw const ConflictException('远端数据已被其他设备修改，请重试同步。');
    }

    await upload(objectKey, data, contentType: 'application/json');
  }

  @override
  Future<void> dispose() async {
    if (_ownClient) _client.close();
  }
}

class _SignedRequest {
  final Map<String, String> headers;
  const _SignedRequest(this.headers);
}

// ============ AWS Signature Version 4（§6） ============
//
// 抽成纯函数：
//   1. 便于用官方测试向量做「已知答案」单测，避免签名算法悄悄写错
//   2. S3Provider 只是把它接起来的胶水

class AwsSigV4 {
  const AwsSigV4._();

  static const String algorithm = 'AWS4-HMAC-SHA256';
  static const String service = 's3';

  static String _pad2(int n) => n.toString().padLeft(2, '0');

  /// 20130524
  static String dateStamp(DateTime utc) =>
      '${utc.year}${_pad2(utc.month)}${_pad2(utc.day)}';

  /// 20130524T000000Z
  static String amzTimestamp(DateTime utc) => '${dateStamp(utc)}T'
      '${_pad2(utc.hour)}${_pad2(utc.minute)}${_pad2(utc.second)}Z';

  static List<int> _hmac(List<int> key, String data) =>
      Hmac(sha256, key).convert(utf8.encode(data)).bytes;

  static String _hmacHex(List<int> key, String data) =>
      Hmac(sha256, key).convert(utf8.encode(data)).toString();

  /// 派生签名密钥：kDate -> kRegion -> kService -> kSigning
  static List<int> signingKey(String secret, String dateStamp, String region) {
    final kDate = _hmac(utf8.encode('AWS4$secret'), dateStamp);
    final kRegion = _hmac(kDate, region);
    final kService = _hmac(kRegion, service);
    return _hmac(kService, 'aws4_request');
  }

  /// [headers] 使用「小写头名 -> 值」，**必须包含 host**。
  /// 返回 Authorization 头的完整取值。
  static String sign({
    required String method,
    required String canonicalUri,
    required String canonicalQueryString,
    required Map<String, String> headers,
    required List<int> payload,
    required String accessKeyId,
    required String accessKeySecret,
    required String region,
    required DateTime timestamp,
  }) {
    final names = <String>[];
    final values = <String, String>{};
    for (final entry in headers.entries) {
      final name = entry.key.toLowerCase();
      names.add(name);
      values[name] = entry.value.trim();
    }
    names.sort();

    final canonicalHeaders = StringBuffer();
    for (final name in names) {
      canonicalHeaders.write('$name:${values[name]}\n');
    }
    final signedHeaders = names.join(';');
    final payloadHash = sha256Hex(payload);

    final canonicalRequest = [
      method,
      canonicalUri,
      canonicalQueryString,
      canonicalHeaders.toString(),
      signedHeaders,
      payloadHash,
    ].join('\n');

    final stamp = amzTimestamp(timestamp);
    final date = dateStamp(timestamp);
    final scope = '$date/$region/$service/aws4_request';
    final stringToSign = [
      algorithm,
      stamp,
      scope,
      sha256Hex(utf8.encode(canonicalRequest)),
    ].join('\n');

    final signature =
        _hmacHex(signingKey(accessKeySecret, date, region), stringToSign);

    return '$algorithm '
        'Credential=$accessKeyId/$scope, '
        'SignedHeaders=$signedHeaders, '
        'Signature=$signature';
  }
}

// ---------- XML 工具（S3 响应带命名空间，这里按 local name 匹配） ----------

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

String _childText(XmlElement parent, String localName) {
  for (final child in parent.children.whereType<XmlElement>()) {
    if (child.name.local == localName) return child.innerText;
  }
  return '';
}

String _s3ErrorDetail(String body) {
  final text = body.trim();
  if (text.isEmpty) return '';
  try {
    final doc = XmlDocument.parse(text);
    final code = _firstText(doc, 'Code');
    final message = _firstText(doc, 'Message');
    return [code, message].where((e) => e.isNotEmpty).join(': ');
  } catch (_) {
    return text.length <= 200 ? text : text.substring(0, 200);
  }
}
