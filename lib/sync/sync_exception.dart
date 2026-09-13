import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

// ============ 统一同步异常体系（开发文档 §32 / §18 / §37） ============
//
// 约定：
//   message —— 用户能看懂的中文提示，UI 直接展示
//   cause   —— 技术细节，只写开发日志，不展示给用户

sealed class SyncException implements Exception {
  const SyncException(this.message, {this.cause});

  /// 用户可读的中文提示
  final String message;

  /// 技术细节（网络原始错误、HTTP 响应体等）
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType: $message${cause == null ? '' : ' (cause: $cause)'}';

  /// HTTP 状态码 -> 语义化异常（§37「测试连接」需要展示具体原因）
  static SyncException fromStatus(int status, {String? detail}) {
    final extra = (detail == null || detail.trim().isEmpty)
        ? ''
        : '（${_short(detail)}）';
    return switch (status) {
      301 || 307 || 308 => NetworkException(
          'Endpoint 或 Region 配置不正确，服务器要求重定向。',
          cause: status,
        ),
      401 => AuthenticationException(
          '认证失败，请检查 AccessKey / 用户名密码。',
          cause: status,
        ),
      403 => PermissionException(
          '没有访问权限，请检查账号权限或 Bucket 策略。$extra',
          cause: status,
        ),
      404 => const NotFoundException('Bucket 或远程目录不存在。'),
      409 => const ConflictException('远端存在冲突（父目录缺失或资源冲突）。'),
      412 => const ConflictException('远端数据已被其他设备修改，请重试同步。'),
      >= 500 => NetworkException('服务器错误（HTTP $status）。', cause: status),
      _ => UnknownSyncException('同步请求失败（HTTP $status）。$extra', cause: status),
    };
  }

  /// 把任意错误包装成 SyncException（含 Flutter Web 的 CORS 特判）
  static SyncException wrap(Object error, {required String action}) {
    if (error is SyncException) return error;
    if (kIsWeb) {
      // 浏览器里 fetch 失败只会给出笼统错误：跨域被拒 / 网络不可达
      return CorsException(
        '服务器拒绝浏览器跨域请求，请检查 CORS 配置。',
        cause: error,
      );
    }
    return NetworkException('$action失败：网络异常，请检查网络连接。', cause: error);
  }

  static String _short(String s) =>
      s.length <= 160 ? s : '${s.substring(0, 160)}…';
}

/// 配置缺失 / 配置非法
class ConfigurationException extends SyncException {
  const ConfigurationException(super.message, {super.cause});
}

/// 兜底：未归类的同步错误
class UnknownSyncException extends SyncException {
  const UnknownSyncException(super.message, {super.cause});
}

/// 网络异常（超时 / DNS / 连接中断 / 5xx）
class NetworkException extends SyncException {
  const NetworkException(super.message, {super.cause});
}

/// 浏览器跨域被拒绝（§18：不能提示成「密码错误」）
class CorsException extends SyncException {
  const CorsException(super.message, {super.cause});
}

/// 认证失败（401）
class AuthenticationException extends SyncException {
  const AuthenticationException(super.message, {super.cause});
}

/// 权限不足（403）
class PermissionException extends SyncException {
  const PermissionException(super.message, {super.cause});
}

/// 资源不存在（404）
class NotFoundException extends SyncException {
  const NotFoundException(super.message, {super.cause});

  /// 远端没有任何同步数据的标记异常（不算错误，用于首次同步判定）
  static const empty = NotFoundException('远端还没有同步数据。');
}

/// 并发冲突（412 / 409）
class ConflictException extends SyncException {
  const ConflictException(super.message, {super.cause});
}

/// manifest.json 损坏 / 结构非法（§44-19）
class InvalidManifestException extends SyncException {
  const InvalidManifestException(super.message, {super.cause});
}

/// JSON 序列化 / 反序列化失败
class SerializationException extends SyncException {
  const SerializationException(super.message, {super.cause});
}

/// 数据异常变化保护（§43）：本地数据突然大幅缩小 / 膨胀，暂停同步等用户确认
class DataAnomalyException extends SyncException {
  const DataAnomalyException(super.message, {super.cause});
}

/// 计算 hex(sha256(bytes))，S3 签名与内容哈希共用
String sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();
