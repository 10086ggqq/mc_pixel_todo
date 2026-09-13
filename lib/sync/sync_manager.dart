import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/local_repository.dart';
import 'conflict_resolver.dart';
import 'credential_provider.dart';
import 'encryption_service.dart';
import 'providers/cloud_provider.dart';
import 'providers/s3_provider.dart';
import 'providers/webdav_provider.dart';
import 'secret_store.dart';
import 'sync_config.dart';
import 'sync_engine.dart';
import 'sync_exception.dart';
import 'sync_metadata_store.dart';
import 'sync_result.dart';
import 'sync_status.dart';

// ============ SyncManager（开发文档 §11 / §30 / §34 / §35 / §38） ============
//
// 职责：
//   1. 保存 / 读取同步配置（非敏感项进 SharedPreferences，密钥进安全存储）
//   2. 根据当前 Provider 类型构造 S3Provider / WebDavProvider，交给 SyncEngine
//   3. 同步锁（§30）、防抖自动同步（§38）、状态广播（§34）
//   4. 提供「测试连接」（§37）与「清除当前同步配置」（§35）
//
// UI 只跟 SyncManager 打交道，完全看不到 S3 / WebDAV 的差异。

class SyncManager extends ChangeNotifier {
  SyncManager({
    required this.local,
    required this.onLocalApplied,
    this.clientFactory,
  });

  final LocalRepository local;

  /// 远端数据写回本地之后通知 UI 刷新
  final Future<void> Function() onLocalApplied;

  /// 测试注入用的 HTTP 客户端工厂
  final http.Client Function()? clientFactory;

  static const String prefsKey = 'mc_pixel_todo_sync_settings_v1';

  static const Duration debounceDuration = Duration(seconds: 4); // §38：3~5 秒

  final SyncMetadataStore metadataStore = SyncMetadataStore();

  SyncSettings settings = SyncSettings();
  S3Config s3Config = const S3Config();
  WebDavConfig webDavConfig = const WebDavConfig();

  /// 预留：未来接入 AES-GCM 时替换实现即可（§40）
  EncryptionService encryption = const NoOpEncryptionService();

  /// UI 注入：首次同步需要用户决策时回调（返回 null 表示暂不处理）
  Future<FirstSyncChoice?> Function(FirstSyncSituation situation)?
      firstSyncResolver;

  SyncStatus _status = SyncStatus.idle;
  SyncResult? _lastResult;
  DateTime? _lastSyncAt;
  bool _syncing = false;
  bool _anomalyOverride = false;
  bool _disposed = false;
  Timer? _debounce;

  // ---------------------------------------------------------------- 只读状态

  SyncStatus get status => _status;
  SyncResult? get lastResult => _lastResult;
  DateTime? get lastSyncAt => _lastSyncAt;
  bool get syncing => _syncing;
  SyncStats get stats => metadataStore.meta.stats;
  String get deviceId => metadataStore.deviceId;
  bool get secureStorageFallback => SecretStore.usingMemoryFallback;

  /// 当前服务的稳定标识（切换服务后必然不同）
  String get providerKey =>
      settings.activeProvider == CloudProviderType.s3
          ? s3Config.identity
          : webDavConfig.identity;

  /// 当前配置是否足以发起同步
  bool get isConfigured => switch (settings.activeProvider) {
        CloudProviderType.s3 => s3Config.isConfigured &&
            (s3Config.stsEndpoint.trim().isNotEmpty ||
                s3Config.hasLocalCredential),
        CloudProviderType.webdav => webDavConfig.isConfigured,
      };

  bool get hasS3Secret => s3Config.accessKeySecret.isNotEmpty;

  bool get hasWebDavPassword => webDavConfig.password.isNotEmpty;

  bool get hasS3Credential =>
      s3Config.accessKeyId.isNotEmpty && s3Config.accessKeySecret.isNotEmpty;

  // ---------------------------------------------------------------- 初始化

  Future<void> load() async {
    await metadataStore.load();

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        settings = SyncSettings.fromJson(_asMap(map['settings']));
        s3Config = S3Config.fromJson(_asMap(map['s3']));
        webDavConfig = WebDavConfig.fromJson(_asMap(map['webdav']));
      }
    } catch (_) {
      // 配置损坏时回到默认值，不影响本地业务数据
    }

    // 密钥从安全存储取回（绝不落 SharedPreferences）
    final accessKeyId =
        await SecretStore.read(SecretStore.s3AccessKeyIdKey) ?? '';
    final accessKeySecret =
        await SecretStore.read(SecretStore.s3SecretKey) ?? '';
    final sessionToken =
        await SecretStore.read(SecretStore.s3SessionTokenKey);
    final password =
        await SecretStore.read(SecretStore.webDavPasswordKey) ?? '';

    s3Config = s3Config.copyWith(
      accessKeyId: accessKeyId,
      accessKeySecret: accessKeySecret,
      sessionToken: sessionToken,
    );
    webDavConfig = webDavConfig.copyWith(password: password);

    _lastSyncAt = metadataStore.meta.lastSyncAt;
    _notify();
  }

  static Map<String, dynamic> _asMap(Object? v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKey,
        jsonEncode({
          'settings': settings.toJson(),
          's3': s3Config.toJson(), // 不含 Secret（§39）
          'webdav': webDavConfig.toJson(), // 不含密码（§39）
        }),
      );
    } catch (_) {
      // 忽略：写失败只影响下次启动的配置回填
    }
  }

  // ---------------------------------------------------------------- 配置读写

  Future<void> saveS3Config(S3Config config) async {
    s3Config = config.copyWith(
      accessKeyId: s3Config.accessKeyId,
      accessKeySecret: s3Config.accessKeySecret,
      sessionToken: s3Config.sessionToken,
    );
    await _persist();
    _notify();
  }

  /// 保存 S3 / OSS 凭证（写入安全存储，§16）
  Future<void> saveS3Credentials({
    required String accessKeyId,
    required String accessKeySecret,
    String? sessionToken,
  }) async {
    await SecretStore.write(SecretStore.s3AccessKeyIdKey, accessKeyId);
    await SecretStore.write(SecretStore.s3SecretKey, accessKeySecret);
    await SecretStore.write(SecretStore.s3SessionTokenKey, sessionToken);
    s3Config = s3Config.copyWith(
      accessKeyId: accessKeyId,
      accessKeySecret: accessKeySecret,
      sessionToken: sessionToken,
      clearSessionToken: (sessionToken ?? '').isEmpty,
    );
    _notify();
  }

  Future<void> clearS3Credentials() async {
    await SecretStore.delete(SecretStore.s3AccessKeyIdKey);
    await SecretStore.delete(SecretStore.s3SecretKey);
    await SecretStore.delete(SecretStore.s3SessionTokenKey);
    s3Config = s3Config.copyWith(
      accessKeyId: '',
      accessKeySecret: '',
      clearSessionToken: true,
    );
    _notify();
  }

  /// 保存 WebDAV 配置（密码写入安全存储，§15）
  Future<void> saveWebDavConfig(WebDavConfig config) async {
    webDavConfig = config;
    await SecretStore.write(SecretStore.webDavPasswordKey, config.password);
    await _persist();
    _notify();
  }

  /// 切换同步服务：不迁移、不删除任何数据（§11 / §29）
  Future<void> setActiveProvider(CloudProviderType type) async {
    if (settings.activeProvider == type) return;
    settings = settings.copyWith(activeProvider: type);
    await _persist();
    _notify();
  }

  Future<void> setAutoSync({
    bool? onStart,
    bool? onChange,
  }) async {
    settings = settings.copyWith(
      autoSyncOnStart: onStart,
      autoSyncOnChange: onChange,
    );
    await _persist();
    _notify();
  }

  Future<void> setConflictStrategy(ConflictStrategy strategy) async {
    settings = settings.copyWith(conflictStrategy: strategy);
    await _persist();
    _notify();
  }

  /// 「清除当前同步配置」：只清配置与密钥，本地与云端数据都不动（§35）
  Future<void> clearCurrentConfig() async {
    final key = providerKey;
    settings = SyncSettings(activeProvider: settings.activeProvider);
    s3Config = const S3Config();
    webDavConfig = const WebDavConfig();
    await SecretStore.clearAll();
    await metadataStore.forgetProvider(key);
    await _persist();
    _status = SyncStatus.idle;
    _lastResult = null;
    _notify();
  }

  // ---------------------------------------------------------------- Provider

  Future<CloudProvider?> _buildProvider() async {
    switch (settings.activeProvider) {
      case CloudProviderType.s3:
        if (!s3Config.isConfigured) return null;
        final CredentialProvider credentials;
        if (s3Config.stsEndpoint.trim().isNotEmpty) {
          // §14：凭证由后端 STS 接口签发，长期 AK 不再参与签名
          credentials = StsCredentialProvider(
            endpoint: Uri.parse(s3Config.stsEndpoint.trim()),
          );
        } else {
          if (!s3Config.hasLocalCredential) return null;
          credentials = LocalCredentialProvider(Credentials(
            accessKeyId: s3Config.accessKeyId,
            accessKeySecret: s3Config.accessKeySecret,
            sessionToken: s3Config.sessionToken,
          ));
        }
        return S3Provider(
          config: s3Config,
          credentials: credentials,
          client: clientFactory?.call(),
        );

      case CloudProviderType.webdav:
        if (!webDavConfig.isConfigured) return null;
        return WebDavProvider(
          config: webDavConfig,
          client: clientFactory?.call(),
        );
    }
  }

  /// 真实发起请求的连接测试（§37）
  Future<void> testConnection() async {
    final provider = await _buildProvider();
    if (provider == null) {
      throw const ConfigurationException('请先填写完整的配置再测试连接。');
    }
    try {
      await provider.testConnection();
    } finally {
      await provider.dispose();
    }
  }

  // ---------------------------------------------------------------- 同步

  /// 手动 / 自动同步入口；带同步锁（§30）
  ///
  /// 锁必须在第一个 await 之前置位，否则「快速点三次同步」时
  /// 三个调用会同时通过 `_syncing` 检查并发写 manifest。
  Future<SyncResult> syncNow({bool userInitiated = false}) async {
    if (_syncing) return SyncResult.busy(DateTime.now());

    _syncing = true;
    _status = SyncStatus.syncing;
    _notify();

    CloudProvider? provider;
    final override = _anomalyOverride;
    _anomalyOverride = false;

    try {
      provider = await _buildProvider();
      if (provider == null) {
        final result = SyncResult.failure(
          DateTime.now(),
          '请先完成云同步配置。',
          kind: SyncResultKind.failed,
        );
        _lastResult = result;
        _status = SyncStatus.failed;
        return result;
      }

      final engine = SyncEngine(
        provider: provider,
        providerKey: providerKey,
        local: local,
        store: metadataStore,
        strategy: settings.conflictStrategy,
        encryption: encryption,
        anomalyOverride: override,
      );

      var result = await engine.run();

      // ---- 首次同步：需要用户决策（§28）----
      if (result.kind == SyncResultKind.needFirstSyncDecision) {
        final situation = engine.lastSituation ?? FirstSyncSituation.both;
        final resolve = firstSyncResolver;
        final choice = userInitiated
            ? (resolve == null
                ? _defaultChoice(situation)
                : await resolve(situation))
            : null;

        if (choice == null) {
          // 自动同步时不替用户做决定：停在「待确认」，等用户点「立即同步」
          _lastResult = result;
          _status = SyncStatus.conflict;
          return result;
        }
        result = await engine.run(firstChoice: choice);
      }

      _lastResult = result;
      if (result.success) {
        _status = SyncStatus.success;
        _lastSyncAt = result.syncTime;
        await onLocalApplied();
      } else if (result.kind == SyncResultKind.pausedByAnomaly) {
        _status = SyncStatus.conflict;
      } else {
        _status = SyncStatus.failed;
      }
      return result;
    } catch (e) {
      final ex = SyncException.wrap(e, action: '同步');
      final result = SyncResult.failure(DateTime.now(), ex.message);
      _lastResult = result;
      _status = SyncStatus.failed;
      // 开发日志保留技术细节，UI 只展示中文提示（§32）
      debugPrint('[sync] ${provider?.providerName ?? '-'} 失败: $ex');
      return result;
    } finally {
      _syncing = false;
      if (provider != null) {
        try {
          await provider.dispose();
        } catch (_) {}
      }
      _notify();
    }
  }

  /// 默认策略：本地独有 -> 上传；云端独有 -> 下载；两边都有 -> 合并（不静默覆盖）
  static FirstSyncChoice _defaultChoice(FirstSyncSituation situation) =>
      switch (situation) {
        FirstSyncSituation.localOnly => FirstSyncChoice.useLocal,
        FirstSyncSituation.cloudOnly => FirstSyncChoice.useRemote,
        FirstSyncSituation.both => FirstSyncChoice.merge,
      };

  /// App 启动时按设置自动同步（§38）
  Future<void> syncOnAppStart() async {
    if (!settings.autoSyncOnStart) return;
    if (!isConfigured) return;
    await syncNow();
  }

  /// 数据变化后防抖同步（§38）：不是每个字段变化都立刻上传
  void scheduleAutoSync() {
    if (!settings.autoSyncOnChange) return;
    if (!isConfigured) return;
    _debounce?.cancel();
    _debounce = Timer(debounceDuration, () {
      syncNow();
    });
  }

  /// 用户确认「本地数据异常变化是有意的」，放行一次同步（§43）
  void acknowledgeAnomaly() {
    _anomalyOverride = true;
    _status = SyncStatus.idle;
    _notify();
  }

  /// 本地数据被整体替换（清空 / 覆盖导入）后调用：
  /// 重置同步元数据，但不动云端，也不动刚写入的本地数据。
  Future<void> onLocalDataReplaced() async {
    await metadataStore.resetAll();
    _status = SyncStatus.idle;
    _lastResult = null;
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    super.dispose();
  }
}
