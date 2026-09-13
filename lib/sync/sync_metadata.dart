import 'sync_result.dart';

// ============ 本地同步元数据（开发文档 §25 / §26 / §42 / §43） ============
//
// 这份元数据只保存在本机（SharedPreferences 的独立 key），
// 与业务数据、云同步配置完全分离：
//   - 业务数据：mc_pixel_todo_db_v1
//   - 同步配置：mc_pixel_todo_sync_settings_v1（不含任何密钥）
//   - 同步元数据：mc_pixel_todo_sync_meta_v1（本文件）
//   - 密钥：flutter_secure_storage

/// 单个实体的本地同步信息
class EntitySyncInfo {
  /// 本地版本号，内容每变化一次 +1
  int version;

  /// 本地内容哈希（规范化 JSON 的 sha256）
  String hash;

  /// 上次同步成功时该实体的版本号，用于三方比对判断「谁改过」
  int lastSyncedVersion;

  EntitySyncInfo({
    this.version = 0,
    this.hash = '',
    this.lastSyncedVersion = 0,
  });

  factory EntitySyncInfo.fromJson(Map<String, dynamic> j) => EntitySyncInfo(
        version: (j['v'] as num?)?.toInt() ?? 0,
        hash: j['h'] as String? ?? '',
        lastSyncedVersion: (j['s'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {'v': version, 'h': hash, 's': lastSyncedVersion};
}

/// 墓碑：本地删除了实体但必须把「删除」这件事同步出去（§23）
class Tombstone {
  final String id;
  final DateTime deletedAt;
  final int version;
  final String deviceId;

  Tombstone({
    required this.id,
    required this.deletedAt,
    required this.version,
    required this.deviceId,
  });

  factory Tombstone.fromJson(Map<String, dynamic> j) => Tombstone(
        id: (j['id'] ?? '').toString(),
        deletedAt: DateTime.tryParse(j['deletedAt']?.toString() ?? '') ??
            DateTime.now(),
        version: (j['version'] as num?)?.toInt() ?? 1,
        deviceId: j['deviceId']?.toString() ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'deletedAt': deletedAt.toIso8601String(),
        'version': version,
        'deviceId': deviceId,
      };
}

class SyncMetadata {
  SyncMetadata();

  /// 集合名 -> 集合版本号
  final Map<String, int> collectionVersions = {};

  /// 集合名 -> 实体 id -> 同步信息
  final Map<String, Map<String, EntitySyncInfo>> entities = {};

  /// 集合名 -> 墓碑列表
  final Map<String, List<Tombstone>> tombstones = {};

  /// 集合名 -> 上次同步时的存活实体数量（异常保护 §43 用）
  final Map<String, int> lastLiveCounts = {};

  /// 上次同步时整份数据的字节规模（异常保护 §43 用）
  int lastTotalBytes = 0;

  DateTime? lastSyncAt;

  /// 上次同步使用的 Provider 标识；变化 = 首次连接新服务（§28）
  String? lastProviderKey;

  /// 已经完成过首次同步的服务标识。
  /// 与 lastProviderKey 的区别：来回切换服务时不会反复要求「首次同步」决策。
  final List<String> syncedProviders = [];

  /// 累计同步统计
  SyncStats stats = SyncStats();

  Map<String, EntitySyncInfo> _entitiesOf(String c) =>
      entities.putIfAbsent(c, () => <String, EntitySyncInfo>{});

  List<Tombstone> tombstonesOf(String c) =>
      tombstones.putIfAbsent(c, () => <Tombstone>[]);

  EntitySyncInfo? entityOf(String collection, String id) =>
      entities[collection]?[id];

  void putEntity(String collection, String id, EntitySyncInfo info) {
    _entitiesOf(collection)[id] = info;
  }

  /// 汇总所有集合的实体同步信息（map 的可变视图）
  Map<String, EntitySyncInfo> collectionEntities(String collection) =>
      _entitiesOf(collection);

  factory SyncMetadata.fromJson(Map<String, dynamic> j) {
    final m = SyncMetadata();
    final cv = j['collectionVersions'];
    if (cv is Map) {
      cv.forEach((k, v) => m.collectionVersions[k.toString()] =
          (v as num?)?.toInt() ?? 0);
    }
    final es = j['entities'];
    if (es is Map) {
      es.forEach((k, v) {
        if (v is Map) {
          final inner = <String, EntitySyncInfo>{};
          v.forEach((id, info) {
            if (info is Map) {
              inner[id.toString()] =
                  EntitySyncInfo.fromJson(Map<String, dynamic>.from(info));
            }
          });
          m.entities[k.toString()] = inner;
        }
      });
    }
    final ts = j['tombstones'];
    if (ts is Map) {
      ts.forEach((k, v) {
        if (v is List) {
          m.tombstones[k.toString()] = v
              .whereType<Map>()
              .map((e) => Tombstone.fromJson(Map<String, dynamic>.from(e)))
              .toList();
        }
      });
    }
    final lc = j['lastLiveCounts'];
    if (lc is Map) {
      lc.forEach((k, v) =>
          m.lastLiveCounts[k.toString()] = (v as num?)?.toInt() ?? 0);
    }
    m.lastTotalBytes = (j['lastTotalBytes'] as num?)?.toInt() ?? 0;
    m.lastSyncAt = DateTime.tryParse(j['lastSyncAt']?.toString() ?? '');
    m.lastProviderKey = j['lastProviderKey']?.toString();
    final sp = j['syncedProviders'];
    if (sp is List) {
      m.syncedProviders.addAll(sp.map((e) => e.toString()));
    }
    final st = j['stats'];
    if (st is Map) {
      m.stats = SyncStats.fromJson(Map<String, dynamic>.from(st));
    }
    return m;
  }

  Map<String, dynamic> toJson() => {
        'collectionVersions': collectionVersions,
        'entities': entities.map((c, m) =>
            MapEntry(c, m.map((id, info) => MapEntry(id, info.toJson())))),
        'tombstones':
            tombstones.map((c, list) => MapEntry(c, list.map((t) => t.toJson()).toList())),
        'lastLiveCounts': lastLiveCounts,
        'lastTotalBytes': lastTotalBytes,
        'lastSyncAt': lastSyncAt?.toIso8601String(),
        'lastProviderKey': lastProviderKey,
        'syncedProviders': syncedProviders,
        'stats': stats.toJson(),
      };

  /// 清空某个集合的本地同步信息（导入 / 清空数据后调用）
  void clearCollection(String collection) {
    collectionVersions.remove(collection);
    entities.remove(collection);
    tombstones.remove(collection);
    lastLiveCounts.remove(collection);
  }

  /// 忘记某个同步服务：下次连接该服务时重新走「首次同步」流程。
  /// 不会删除本地数据，也不会删除云端数据（§11 / §29）。
  void forgetProvider(String providerKey) {
    syncedProviders.remove(providerKey);
    if (lastProviderKey == providerKey) lastProviderKey = null;
  }
}
