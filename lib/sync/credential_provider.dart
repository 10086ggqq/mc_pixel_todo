import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_exception.dart';

// ============ 凭证抽象（开发文档 §14 / §16 / §17） ============
//
// S3Provider 不关心凭证来自「本地配置」还是「STS 临时凭证」，
// 只依赖 CredentialProvider 这个接口。

class Credentials {
  final String accessKeyId;
  final String accessKeySecret;

  /// STS 临时凭证的会话令牌；长期 AK/SK 时为 null
  final String? sessionToken;

  /// 过期时间；长期凭证为 null
  final DateTime? expiration;

  const Credentials({
    required this.accessKeyId,
    required this.accessKeySecret,
    this.sessionToken,
    this.expiration,
  });

  bool get isTemporary => (sessionToken ?? '').isNotEmpty;

  /// 留 60 秒安全边界
  bool get isExpired =>
      expiration != null &&
      expiration!.isBefore(DateTime.now().add(const Duration(seconds: 60)));

  bool get isValid => accessKeyId.isNotEmpty && accessKeySecret.isNotEmpty;

  Credentials copyWith({
    String? accessKeyId,
    String? accessKeySecret,
    String? sessionToken,
    DateTime? expiration,
  }) =>
      Credentials(
        accessKeyId: accessKeyId ?? this.accessKeyId,
        accessKeySecret: accessKeySecret ?? this.accessKeySecret,
        sessionToken: sessionToken ?? this.sessionToken,
        expiration: expiration ?? this.expiration,
      );
}

abstract class CredentialProvider {
  Future<Credentials> getCredentials();

  /// 强制绕过缓存取一次（凭证失效后重试用）
  Future<Credentials> refresh() => getCredentials();
}

/// 个人使用 / 开发模式：长期 AccessKey（存放在 flutter_secure_storage）
class LocalCredentialProvider implements CredentialProvider {
  Credentials _cached;

  LocalCredentialProvider(this._cached);

  @override
  Future<Credentials> getCredentials() async => _cached;

  @override
  Future<Credentials> refresh() async => _cached;

  void update(Credentials c) => _cached = c;
}

/// 生产环境推荐：由自建后端签发 STS 临时凭证（§14 / §50.16）
///
/// 约定的后端响应体（JSON）：
/// {
///   "accessKeyId": "...",
///   "accessKeySecret": "...",
///   "securityToken": "...",
///   "expiration": "2026-09-13T12:00:00Z"
/// }
class StsCredentialProvider implements CredentialProvider {
  final Uri endpoint;

  /// 可选：调用后端时携带的自定义请求头（如自有鉴权 token）
  final Map<String, String> headers;

  Credentials? _cached;

  StsCredentialProvider({required this.endpoint, this.headers = const {}});

  @override
  Future<Credentials> getCredentials() async {
    final cached = _cached;
    if (cached != null && !cached.isExpired) return cached;

    http.Response resp;
    try {
      resp = await http
          .get(endpoint, headers: headers)
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      throw SyncException.wrap(e, action: '获取临时凭证');
    }
    if (resp.statusCode != 200) {
      throw SyncException.fromStatus(resp.statusCode, detail: resp.body);
    }

    try {
      final map = jsonDecode(resp.body) as Map<String, dynamic>;
      final c = Credentials(
        accessKeyId: (map['accessKeyId'] ??
                map['AccessKeyId'] ??
                map['accessKeyID'] ??
                '')
            .toString(),
        accessKeySecret: (map['accessKeySecret'] ??
                map['AccessKeySecret'] ??
                map['secretAccessKey'] ??
                '')
            .toString(),
        sessionToken:
            (map['securityToken'] ?? map['sessionToken'] ?? map['SessionToken'])
                ?.toString(),
        expiration: DateTime.tryParse(
            (map['expiration'] ?? map['Expiration'] ?? '').toString()),
      );
      if (!c.isValid) {
        throw const SerializationException('STS 接口返回的凭证为空。');
      }
      _cached = c;
      return c;
    } on SyncException {
      rethrow;
    } catch (e) {
      throw SerializationException('STS 接口返回格式不正确。', cause: e);
    }
  }

  @override
  Future<Credentials> refresh() async {
    _cached = null;
    return getCredentials();
  }
}
