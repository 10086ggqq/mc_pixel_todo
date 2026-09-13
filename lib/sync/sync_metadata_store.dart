import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'sync_metadata.dart';

// ============ 同步元数据持久化（设备 ID + 增量同步所需的版本信息） ============

class SyncMetadataStore {
  /// [deviceIdOverride] / [storageNamespace] 仅用于测试（模拟两台设备互不干扰）。
  /// 生产环境两者都留空：设备 ID 自动生成并持久化，存储 key 使用默认值。
  SyncMetadataStore({String? deviceIdOverride, String? storageNamespace})
      : _deviceId = deviceIdOverride ?? '',
        _namespace = storageNamespace ?? '';

  static const _metaKeySuffix = 'mc_pixel_todo_sync_meta_v1';
  static const _deviceIdKeySuffix = 'mc_pixel_todo_device_id';

  final String _namespace;
  String get _metaKey => '$_namespace$_metaKeySuffix';
  String get _deviceIdKey => '$_namespace$_deviceIdKeySuffix';

  SyncMetadata _meta = SyncMetadata();
  String _deviceId = '';

  SyncMetadata get meta => _meta;

  /// 稳定设备 ID：首次运行生成，之后永久保存（§21）
  String get deviceId => _deviceId;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    if (_deviceId.isEmpty) {
      _deviceId = prefs.getString(_deviceIdKey) ?? '';
      if (_deviceId.isEmpty) {
        _deviceId = _generateDeviceId();
        await prefs.setString(_deviceIdKey, _deviceId);
        // 落盘失败也不影响本次运行：内存里已经有值
      }
    }
    final raw = prefs.getString(_metaKey);
    if (raw == null || raw.isEmpty) {
      _meta = SyncMetadata();
      return;
    }
    try {
      _meta = SyncMetadata.fromJson(
          jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // 元数据损坏不能影响业务数据：直接重置，下次同步会重建
      _meta = SyncMetadata();
    }
  }

  Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_metaKey, jsonEncode(_meta.toJson()));
    } catch (_) {
      // 忽略：元数据写失败只影响下次同步的增量判断，不影响数据安全
    }
  }

  /// 覆盖使用（测试注入 / 恢复）
  void replace(SyncMetadata meta) => _meta = meta;

  /// 只清空本机同步元数据，绝不触碰本地业务数据与云端数据（§11 / §29）
  Future<void> forgetProvider(String providerKey) async {
    _meta.forgetProvider(providerKey);
    await save();
  }

  /// 本地数据被整体替换（清空 / 覆盖导入）后重置同步元数据。
  /// 保留累计统计，其余信息清空，下次同步会重新询问同步方式。
  Future<void> resetAll() async {
    final stats = _meta.stats;
    _meta = SyncMetadata()..stats = stats;
    await save();
  }

  static String _generateDeviceId() {
    final rand = Random.secure();
    final hex = List.generate(16, (_) => rand.nextInt(16).toRadixString(16)).join();
    return 'device_$hex';
  }
}
