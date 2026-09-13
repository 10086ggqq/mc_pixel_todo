import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// ============ 密钥安全存储（开发文档 §13 / §15 / §16 / §17） ============
//
// 绝对不落 SharedPreferences / JSON / 日志：
//   - S3 AccessKey Secret
//   - S3 STS sessionToken
//   - WebDAV 密码
//
// 使用 flutter_secure_storage：
//   Android -> EncryptedSharedPreferences / Keystore
//   Windows -> DPAPI
//   Web     -> WebCrypto（浏览器加密后存 localStorage）
//
// 若当前平台安全存储不可用（例如缺少系统密钥环），
// 退化为「仅本次运行有效」的内存存储，并对外暴露 usingMemoryFallback，
// 让 UI 能提示用户，而不会把明文悄悄写进 SharedPreferences。

class SecretStore {
  SecretStore._();

  static const String s3AccessKeyIdKey = 'mcpixeltodo.sync.s3.accessKeyId';
  static const String s3SecretKey = 'mcpixeltodo.sync.s3.accessKeySecret';
  static const String s3SessionTokenKey = 'mcpixeltodo.sync.s3.sessionToken';
  static const String webDavPasswordKey = 'mcpixeltodo.sync.webdav.password';

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static final Map<String, String> _memory = {};
  static bool _fallback = false;

  /// 安全存储不可用，当前会话的密钥只存在于内存中
  static bool get usingMemoryFallback => _fallback;

  /// 测试注入：直接使用内存实现，避免依赖平台通道
  static void useMemoryOnlyForTesting() {
    _fallback = true;
    _memory.clear();
  }

  static Future<String?> read(String key) async {
    if (_memory.containsKey(key)) return _memory[key];
    if (_fallback) return null;
    try {
      final value = await _storage.read(key: key);
      if (value != null && value.isNotEmpty) _memory[key] = value;
      return value;
    } catch (_) {
      _fallback = true;
      return null;
    }
  }

  static Future<void> write(String key, String? value) async {
    if (value == null || value.isEmpty) {
      _memory.remove(key);
      if (_fallback) return;
      try {
        await _storage.delete(key: key);
      } catch (_) {
        _fallback = true;
      }
      return;
    }

    _memory[key] = value;
    if (_fallback) return;
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      _fallback = true;
    }
  }

  static Future<void> delete(String key) => write(key, null);

  /// 清除当前同步配置时一并清空密钥（§35「清除当前同步配置」）
  static Future<void> clearAll() async {
    for (final key in [
      s3AccessKeyIdKey,
      s3SecretKey,
      s3SessionTokenKey,
      webDavPasswordKey,
    ]) {
      await delete(key);
    }
  }
}
