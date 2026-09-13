import 'dart:convert';
import 'dart:typed_data';

// ============ 加密架构预留（开发文档 §40） ============
//
// 数据流：
//   Local Data → Serializer → EncryptionService → CloudProvider
//
// 第一阶段只提供 NoOpEncryptionService；
// 未来接入 AES-GCM 时，只需替换 SyncManager 里注入的实现，
// SyncEngine / CloudProvider 完全不需要改动。

abstract class EncryptionService {
  /// 是否真正启用了加密（UI 可据此提示用户）
  bool get enabled;

  /// 上传前调用
  Future<List<int>> encrypt(List<int> plainBytes);

  /// 下载后调用
  Future<List<int>> decrypt(List<int> cipherBytes);

  /// 用于兼容性判断：不同密钥的设备不能混用同一远端目录
  String get keyFingerprint;
}

/// 第一阶段实现：不做任何处理，保持明文（与旧数据完全兼容）
class NoOpEncryptionService implements EncryptionService {
  const NoOpEncryptionService();

  @override
  bool get enabled => false;

  @override
  Future<List<int>> encrypt(List<int> plainBytes) async => plainBytes;

  @override
  Future<List<int>> decrypt(List<int> cipherBytes) async => cipherBytes;

  @override
  String get keyFingerprint => 'none';
}

/// 占位：未来 AES-GCM(256) + PBKDF2 派生密钥的实现位置。
/// 保留构造签名，保证 SyncEngine 侧代码可以提前按此接口注入。
class AesGcmEncryptionService implements EncryptionService {
  final String _passphrase;
  final String _salt;

  AesGcmEncryptionService({
    required String passphrase,
    required String salt,
  })  : _passphrase = passphrase,
        _salt = salt;

  @override
  bool get enabled => true;

  @override
  Future<List<int>> encrypt(List<int> plainBytes) {
    throw UnimplementedError('E2E 加密计划在下一阶段实现（AES-GCM）。');
  }

  @override
  Future<List<int>> decrypt(List<int> cipherBytes) {
    throw UnimplementedError('E2E 加密计划在下一阶段实现（AES-GCM）。');
  }

  @override
  String get keyFingerprint => base64Url
      .encode(utf8.encode(_passphrase))
      .substring(0, 4); // 仅用于冲突提示，不泄露密钥

  @override
  String toString() => 'AesGcmEncryptionService(salt=$_salt)';
}

/// 便于未来扩展的字节工具
Uint8List asBytes(List<int> data) =>
    data is Uint8List ? data : Uint8List.fromList(data);
