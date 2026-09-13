import 'sync_exception.dart';

// ============ SyncManifest（开发文档 §20 / §42） ============
// 远端 manifest.json 的结构，S3 与 WebDAV 完全一致。

/// 单个集合（tasks / habits / …）的元信息
class CollectionMetadata {
  /// 单调递增的版本号，任何一次内容变化都会 +1
  final int version;

  final DateTime updatedAt;

  /// 远端对象的 ETag（S3 为 MD5，WebDAV 由服务器返回；用于并发写）
  final String? etag;

  /// 内容哈希（sha256 of 规范化 JSON），换 Provider 后依然可比对
  final String hash;

  /// 条目数量（含 Tombstone），用于校验与异常保护
  final int itemCount;

  const CollectionMetadata({
    required this.version,
    required this.updatedAt,
    this.etag,
    this.hash = '',
    this.itemCount = 0,
  });

  CollectionMetadata copyWith({
    int? version,
    DateTime? updatedAt,
    String? etag,
    String? hash,
    int? itemCount,
  }) =>
      CollectionMetadata(
        version: version ?? this.version,
        updatedAt: updatedAt ?? this.updatedAt,
        etag: etag ?? this.etag,
        hash: hash ?? this.hash,
        itemCount: itemCount ?? this.itemCount,
      );

  factory CollectionMetadata.fromJson(Map<String, dynamic> j) =>
      CollectionMetadata(
        version: (j['version'] as num?)?.toInt() ?? 0,
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        etag: j['etag'] as String?,
        hash: j['hash'] as String? ?? '',
        itemCount: (j['itemCount'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'version': version,
        'updatedAt': updatedAt.toIso8601String(),
        if (etag != null) 'etag': etag,
        'hash': hash,
        'itemCount': itemCount,
      };
}

class SyncManifest {
  /// 结构版本，未来做数据迁移用
  final int schemaVersion;

  /// 最近一次写入 manifest 的设备
  final String deviceId;

  final DateTime updatedAt;

  /// 集合名 -> 元信息
  final Map<String, CollectionMetadata> collections;

  /// 远端曾出现过的设备列表（用于「设备识别 / 调试」§21）
  final List<String> devices;

  const SyncManifest({
    this.schemaVersion = kManifestSchemaVersion,
    required this.deviceId,
    required this.updatedAt,
    this.collections = const {},
    this.devices = const [],
  });

  static const int kManifestSchemaVersion = 1;

  CollectionMetadata? collection(String name) => collections[name];

  SyncManifest copyWith({
    String? deviceId,
    DateTime? updatedAt,
    Map<String, CollectionMetadata>? collections,
    List<String>? devices,
  }) =>
      SyncManifest(
        schemaVersion: schemaVersion,
        deviceId: deviceId ?? this.deviceId,
        updatedAt: updatedAt ?? this.updatedAt,
        collections: collections ?? this.collections,
        devices: devices ?? this.devices,
      );

  /// 空的远端（首次连接）
  factory SyncManifest.empty(String deviceId) => SyncManifest(
        deviceId: deviceId,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
      );

  factory SyncManifest.fromJson(Map<String, dynamic> j) {
    final rawCollections = j['collections'];
    final collections = <String, CollectionMetadata>{};
    if (rawCollections is Map) {
      rawCollections.forEach((k, v) {
        if (v is Map) {
          collections[k.toString()] =
              CollectionMetadata.fromJson(Map<String, dynamic>.from(v));
        }
      });
    }
    final schemaVersion = (j['schemaVersion'] as num?)?.toInt() ?? 0;
    if (schemaVersion > kManifestSchemaVersion) {
      throw InvalidManifestException(
        '远端数据由更高版本的应用创建（schemaVersion=$schemaVersion），请先升级应用。',
      );
    }
    return SyncManifest(
      schemaVersion: schemaVersion == 0 ? kManifestSchemaVersion : schemaVersion,
      deviceId: j['deviceId'] as String? ?? '',
      updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      collections: collections,
      devices: (j['devices'] as List?)?.map((e) => e.toString()).toList() ??
          const [],
    );
  }

  Map<String, dynamic> toJson() => {
        'schemaVersion': schemaVersion,
        'deviceId': deviceId,
        'updatedAt': updatedAt.toIso8601String(),
        'collections': collections.map((k, v) => MapEntry(k, v.toJson())),
        'devices': devices,
      };
}
