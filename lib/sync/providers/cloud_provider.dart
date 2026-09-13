import 'dart:convert';

// ============ CloudProvider 抽象（开发文档 §3 / §9） ============
//
// SyncEngine 只认识这个接口，完全不知道背后是 S3 / OSS / R2 / MinIO 还是 WebDAV。
// 因此 SyncEngine 里不会出现 `if (providerType == ...)` 这类分支。
//
// 约定：objectKey 一律是「相对 basePath 的路径」，例如：
//   manifest.json
//   data/tasks.json
//   devices/device_ab12.json
// 各 Provider 负责把 basePath 拼进去，并在 list() 里把 basePath 剥掉，
// 这样两种协议在 SyncEngine 眼中完全一致（§19）。

abstract class CloudProvider {
  /// 诊断用名称（不参与同步逻辑）
  String get providerName;

  /// 上传对象（PUT Object / WebDAV PUT）
  Future<void> upload(String objectKey, List<int> data, {String? contentType});

  /// 下载对象；对象不存在返回 null
  Future<List<int>?> download(String objectKey);

  /// 删除对象；对象不存在不报错
  Future<void> delete(String objectKey);

  /// 列举对象，返回相对 basePath 的 objectKey
  Future<List<RemoteFile>> list({String? prefix});

  /// 对象是否存在（HEAD Object / PROPFIND Depth:0）
  Future<bool> exists(String objectKey);

  /// 读取对象元信息（HEAD Object）
  Future<RemoteFile?> stat(String objectKey);

  /// 测试连接：必须真的发起请求（§37）
  Future<bool> testConnection();

  /// 条件写 manifest（§42）
  ///
  /// [expectedEtag] 为 null 表示「仅当对象不存在时才允许写入」，
  /// 非 null 表示「仅当远端 ETag 与它一致时才允许写入」。
  /// 条件不满足时务必抛出 [ConflictException]，由 SyncEngine 重新拉取后重试。
  Future<void> compareAndSetManifest(
    String objectKey,
    List<int> data, {
    String? expectedEtag,
  });

  Future<void> dispose();
}

class RemoteFile {
  final String objectKey;
  final int size;
  final DateTime? modifiedAt;
  final String? etag;

  const RemoteFile({
    required this.objectKey,
    this.size = 0,
    this.modifiedAt,
    this.etag,
  });

  @override
  String toString() => 'RemoteFile($objectKey, size=$size, etag=$etag)';
}

// ---------- 两个 Provider 共用的工具 ----------

/// RFC 3986 预留字符以外的字节统一百分号编码（AWS SigV4 / WebDAV 都要求）
String uriEncode(String input, {bool encodeSlash = true}) {
  final buf = StringBuffer();
  for (final byte in utf8.encode(input)) {
    final char = String.fromCharCode(byte);
    final unreserved = (byte >= 0x41 && byte <= 0x5A) || // A-Z
        (byte >= 0x61 && byte <= 0x7A) || // a-z
        (byte >= 0x30 && byte <= 0x39) || // 0-9
        char == '-' ||
        char == '_' ||
        char == '.' ||
        char == '~';
    if (unreserved) {
      buf.write(char);
    } else if (char == '/' && !encodeSlash) {
      buf.write('/');
    } else {
      buf.write('%${byte.toRadixString(16).toUpperCase().padLeft(2, '0')}');
    }
  }
  return buf.toString();
}

/// 逐段编码路径（保留分隔用的 '/'），空段被丢弃
String encodePath(String path) {
  final segments = path
      .split('/')
      .where((s) => s.isNotEmpty)
      .map((s) => uriEncode(s, encodeSlash: false));
  return '/${segments.join('/')}';
}

/// 归一化 basePath：去掉首尾多余的 '/'，非空时补上结尾 '/'
String normalizeBasePath(String raw) {
  var p = raw.trim().replaceAll('\\', '/');
  while (p.startsWith('/')) {
    p = p.substring(1);
  }
  if (p.isEmpty) return '';
  if (!p.endsWith('/')) p = '$p/';
  return p;
}

/// 去掉 ETag 的引号与弱校验前缀
String normalizeEtag(String? raw) {
  if (raw == null) return '';
  var e = raw.trim();
  if (e.startsWith('W/')) e = e.substring(2);
  e = e.replaceAll('"', '');
  return e;
}

/// 解析 HTTP 日期：优先 ISO8601，其次 RFC 1123（WebDAV 常用）
DateTime? parseHttpDate(String? raw) {
  if (raw == null) return null;
  final v = raw.trim();
  if (v.isEmpty) return null;
  final iso = DateTime.tryParse(v);
  if (iso != null) return iso;

  final m = RegExp(r'^[A-Za-z]{3},\s*(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+'
          r'(\d{2}):(\d{2}):(\d{2})')
      .firstMatch(v);
  if (m == null) return null;
  const months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };
  final month = months[m.group(2)!.toLowerCase()];
  if (month == null) return null;
  return DateTime.utc(
    int.parse(m.group(3)!),
    month,
    int.parse(m.group(1)!),
    int.parse(m.group(4)!),
    int.parse(m.group(5)!),
    int.parse(m.group(6)!),
  );
}

