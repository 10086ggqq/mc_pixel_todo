import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../data/local_repository.dart';
import 'conflict_resolver.dart';
import 'encryption_service.dart';
import 'providers/cloud_provider.dart';
import 'sync_config.dart';
import 'sync_exception.dart';
import 'sync_manifest.dart';
import 'sync_metadata.dart';
import 'sync_metadata_store.dart';
import 'sync_result.dart';
import 'sync_util.dart';

// ============ SyncEngine（开发文档 §24 ~ §31 / §42 / §43） ============
//
// 职责：Local ↔ Cloud 的双向增量同步。
//
// 它只认识两样东西：
//   1. CloudProvider  —— 远端是什么协议完全不知道（§9）
//   2. LocalRepository —— 本地数据以「集合 + JSON」形式读写
//
// 同步流程（§24）：
//   读本地元数据 → 读云端 Manifest → 比较版本 → 拉取变化的数据 →
//   判断谁更新 → 检测冲突 → ConflictResolver → 写本地 → 上传 → 更新 Manifest →
//   更新本地元数据 → 返回 SyncResult

/// 首次同步的场景（§28）
enum FirstSyncSituation {
  /// 本地有数据、云端为空
  localOnly,

  /// 本地为空、云端有数据
  cloudOnly,

  /// 两边都有数据
  both,
}

/// 用户对首次同步的选择
enum FirstSyncChoice { useLocal, useRemote, merge }

class SyncEngine {
  SyncEngine({
    required this.provider,
    required this.providerKey,
    required this.local,
    required this.store,
    required this.strategy,
    this.encryption = const NoOpEncryptionService(),
    this.anomalyOverride = false,
  });

  final CloudProvider provider;

  /// 当前同步服务的稳定标识（决定「是否首次连接新服务」）
  final String providerKey;

  final LocalRepository local;
  final SyncMetadataStore store;
  final ConflictStrategy strategy;
  final EncryptionService encryption;

  /// 用户已确认「本地数据异常变化是有意的」，本次放行（§43）
  final bool anomalyOverride;

  /// 最近一次需要用户决策的首次同步场景
  FirstSyncSituation? lastSituation;

  FirstSyncChoice? lastChoice;

  // ---------------------------------------------------------------- 入口

  Future<SyncResult> run({FirstSyncChoice? firstChoice}) async {
    final startedAt = DateTime.now();
    final meta = store.meta;
    final deviceId = store.deviceId;
    final snapshot = local.createSnapshot();

    try {
      // ---- 1. 云端 Manifest ----
      var remote = await _readManifest();

      // ---- 2. 本地数据 ----
      final localRaw = local.readLiveItems();
      final localHasData = localRaw.values.any((l) => l.isNotEmpty);
      final cloudHasData =
          remote != null && remote.manifest.collections.isNotEmpty;

      // ---- 3. 首次连接该服务的判定（§28 / §29）----
      // 只有「从未同步成功过的新服务」才需要用户决策；
      // 在两个已用过的服务之间来回切换时不反复询问（syncedProviders 记录）。
      final isFirstWithProvider = !meta.syncedProviders.contains(providerKey);
      lastChoice = firstChoice;
      if (isFirstWithProvider &&
          (localHasData || cloudHasData) &&
          firstChoice == null) {
        lastSituation = _situationOf(localHasData, cloudHasData);
        return SyncResult(
          success: false,
          kind: SyncResultKind.needFirstSyncDecision,
          syncTime: startedAt,
          firstSync: true,
          errorMessage: '首次连接该同步服务，需要选择同步方式。',
          details: ['本地数据：${localHasData ? '有' : '无'}，云端数据：${cloudHasData ? '有' : '无'}'],
        );
      }

      // ---- 4. 异常数据保护（§43）----
      if (!anomalyOverride) {
        final anomaly = _detectAnomaly(meta, localRaw);
        if (anomaly != null) {
          return SyncResult(
            success: false,
            kind: SyncResultKind.pausedByAnomaly,
            syncTime: startedAt,
            errorMessage: anomaly,
          );
        }
      }

      // ---- 5. 本地实体视图（版本 + 内容哈希 + 墓碑）----
      final localViews = <String, Map<String, _Entity>>{};
      for (final name in SyncLayout.collections) {
        localViews[name] = _buildLocalView(
          name,
          localRaw[name] ?? const [],
          meta,
          deviceId,
          startedAt,
        );
      }
      final localHashes = <String, String>{
        for (final name in SyncLayout.collections)
          name: hashOf(_sortedPayload(localViews[name]!.values
              .where((e) => !e.isTombstone)
              .map((e) => stripSync(e.json))
              .toList())),
      };

      // ---- 6. 逐集合处理 ----
      final details = <String>[];
      final localWrites = <String, List<Map<String, dynamic>>>{};
      final manifestCollections = <String, CollectionMetadata>{};
      var uploaded = 0, downloaded = 0, deleted = 0, conflicts = 0;
      var changedManifest = remote == null;

      for (final name in SyncLayout.collections) {
        final localVersion = meta.collectionVersions[name] ?? 0;
        final remoteMeta = remote?.manifest.collections[name];
        final remoteVersion = remoteMeta?.version ?? 0;
        final localEntities = localViews[name]!;

        // 6.1 是否需要下载远端数据（§25 增量：只有远端更新时才下载）
        List<Map<String, dynamic>>? remoteItems;
        if (firstChoice == FirstSyncChoice.useRemote) {
          remoteItems = remoteMeta == null
              ? const <Map<String, dynamic>>[]
              : await _downloadCollection(name);
        } else if (firstChoice == FirstSyncChoice.useLocal) {
          remoteItems = null;
        } else if (remoteVersion > localVersion) {
          remoteItems = await _downloadCollection(name);
        }

        // 6.2 合并（§26 Last Write Wins / §27 Keep Both）
        final outcome = _mergeCollection(
          name: name,
          localEntities: localEntities,
          remoteItems: remoteItems,
          firstChoice: firstChoice,
          deviceId: deviceId,
          now: startedAt,
          remoteMeta: remoteMeta,
          localVersion: localVersion,
          remoteVersion: remoteVersion,
        );

        // 6.3 写本地（只有内容真的变了才写）
        final mergedLive = outcome.liveItems;
        final mergedLiveHash = hashOf(_sortedPayload(
          mergedLive.map(stripSync).toList(),
        ));
        if (mergedLiveHash != localHashes[name]) {
          localWrites[name] = mergedLive;
        }

        // 6.4 上传（§25 增量：只有内容真的变了才上传）
        final serializedHash = hashOf(outcome.serialized);
        final remoteHash = remoteMeta?.hash ?? '';
        final needPush = remoteMeta == null
            ? outcome.serialized.isNotEmpty
            : serializedHash != remoteHash;

        // 统计口径（§33）：
        //   - 有远端视图时，按逐实体合并结果统计（谁胜出 → 上传 / 下载）；
        //   - 未下载远端数据（远端不更新，或用户选择「以本地为准」）时远端视图为空，
        //     逐实体计数会把所有本地数据都算成上传，因此改按「相对上次同步真正变化
        //     的实体」统计（version > lastSynced），删除同样只算新增的墓碑。
        if (remoteItems == null) {
          if (needPush) {
            for (final e in outcome.entities.values) {
              if (e.version <= e.lastSynced) continue;
              if (e.isTombstone) {
                deleted++;
              } else {
                uploaded++;
              }
            }
          }
        } else {
          uploaded += outcome.uploaded;
          downloaded += outcome.downloaded;
          deleted += outcome.deleted;
          conflicts += outcome.conflicts;
        }

        var finalVersion =
            localVersion > remoteVersion ? localVersion : remoteVersion;
        String? etag = remoteMeta?.etag;

        if (needPush) {
          finalVersion = finalVersion + 1;
          await _uploadCollection(
              name, outcome.serialized, finalVersion, deviceId, startedAt);
          etag = await _etagOf(SyncLayout.dataFile(name));
          changedManifest = true;
          details.add('上传 ${SyncLayout.collectionLabels[name] ?? name}'
              '（v$finalVersion，${outcome.serialized.length} 条）');
        }

        manifestCollections[name] = CollectionMetadata(
          version: finalVersion,
          updatedAt: startedAt,
          etag: etag,
          hash: serializedHash,
          itemCount: outcome.serialized.length,
        );

        // 6.5 更新本地元数据
        meta.collectionVersions[name] = finalVersion;
        final info = <String, EntitySyncInfo>{};
        for (final entry in outcome.entities.entries) {
          info[entry.key] = EntitySyncInfo(
            version: entry.value.version,
            hash: entry.value.contentHash,
            lastSyncedVersion: entry.value.version,
          );
        }
        meta.entities[name] = info;
        meta.tombstones[name] = outcome.entities.values
            .where((e) => e.isTombstone)
            .map((e) => Tombstone(
                  id: entityId(e.json),
                  deletedAt: parseTime(e.json['deletedAt']) ?? startedAt,
                  version: e.version,
                  deviceId: (e.json['deviceId'] ?? deviceId).toString(),
                ))
            .toList();
        meta.lastLiveCounts[name] = mergedLive.length;
      }

      // ---- 7. 写本地 ----
      if (localWrites.isNotEmpty) {
        await local.applyCollections(localWrites);
      }

      // ---- 8. 更新 Manifest（§42 条件写 + 冲突重试）----
      // 只有内容真的有变化、或本设备还没在云端登记过时才写，减少设备间写冲突
      final deviceRegistered =
          remote?.manifest.devices.contains(deviceId) ?? false;
      if (changedManifest || !deviceRegistered) {
        remote = await _writeManifest(
          remote: remote,
          collections: manifestCollections,
          deviceId: deviceId,
          now: startedAt,
        );
      }

      // ---- 9. 写设备信息（§19 devices/device_xxx.json）----
      await _writeDeviceInfo(deviceId, startedAt, manifestCollections);

      // ---- 10. 收尾 ----
      meta.lastSyncAt = startedAt;
      meta.lastProviderKey = providerKey;
      if (!meta.syncedProviders.contains(providerKey)) {
        meta.syncedProviders.add(providerKey);
      }
      meta.lastTotalBytes = local.approximateBytes();
      final result = SyncResult(
        success: true,
        uploaded: uploaded,
        downloaded: downloaded,
        deleted: deleted,
        conflicts: conflicts,
        syncTime: DateTime.now(),
        details: details,
        firstSync: isFirstWithProvider,
      );
      meta.stats.add(result);
      await store.save();
      return result;
    } catch (e) {
      // §31 同步失败保护：任何一步失败都回滚到同步前快照
      try {
        await local.restoreSnapshot(snapshot);
      } catch (_) {
        // 回滚失败说明本地数据本身没被改动
      }
      if (e is SyncException) rethrow;
      throw SyncException.wrap(e, action: '同步');
    }
  }

  // ---------------------------------------------------------------- 本地视图

  /// 组装某个集合的本地实体：
  ///   - 检测本地删除 -> 生成墓碑（§23）
  ///   - 内容变化 -> 版本号 +1（用于 §26 LWW）
  Map<String, _Entity> _buildLocalView(
    String name,
    List<Map<String, dynamic>> rawItems,
    SyncMetadata meta,
    String deviceId,
    DateTime now,
  ) {
    final stored = meta.entities[name] ?? const <String, EntitySyncInfo>{};
    final tombstones = meta.tombstonesOf(name);
    final entities = <String, _Entity>{};

    final liveIds = <String>{};
    for (final item in rawItems) {
      final id = entityId(item);
      if (id.isNotEmpty) liveIds.add(id);
    }

    // 本地曾存在、现在没有了、且尚未记录墓碑 -> 补一条墓碑
    for (final id in stored.keys.toList()) {
      if (liveIds.contains(id)) continue;
      if (tombstones.any((t) => t.id == id)) continue;
      tombstones.add(Tombstone(
        id: id,
        deletedAt: now,
        version: (stored[id]?.version ?? 0) + 1,
        deviceId: deviceId,
      ));
    }

    // 存活实体
    for (final item in rawItems) {
      final id = entityId(item);
      if (id.isEmpty) continue; // 坏数据：跳过，不影响其余数据
      final contentHash = hashOf(stripSync(item));
      final prev = stored[id];
      final version = prev == null
          ? 1
          : (prev.hash == contentHash ? prev.version : prev.version + 1);
      entities[id] = _Entity(
        json: withSyncFields(item, version: version, deviceId: deviceId),
        version: version,
        lastSynced: prev?.lastSyncedVersion ?? 0,
        contentHash: contentHash,
        isTombstone: false,
      );
    }

    // 墓碑
    for (final t in tombstones) {
      final prev = stored[t.id];
      entities[t.id] = _Entity(
        json: t.toJson(),
        version: t.version,
        lastSynced: prev?.lastSyncedVersion ?? 0,
        contentHash: hashOf({'id': t.id, '__deleted': true}),
        isTombstone: true,
      );
    }

    return entities;
  }

  // ---------------------------------------------------------------- 合并

  _CollectionOutcome _mergeCollection({
    required String name,
    required Map<String, _Entity> localEntities,
    required List<Map<String, dynamic>>? remoteItems,
    required FirstSyncChoice? firstChoice,
    required String deviceId,
    required DateTime now,
    required CollectionMetadata? remoteMeta,
    required int localVersion,
    required int remoteVersion,
  }) {
    final resolver =
        ConflictResolver(strategy: strategy, deviceId: deviceId);

    final remoteEntities = <String, _Entity>{};
    if (remoteItems != null) {
      for (final item in remoteItems) {
        final id = entityId(item);
        if (id.isEmpty) continue;
        remoteEntities[id] = _Entity(
          json: item,
          version: (item['version'] as num?)?.toInt() ?? 0,
          lastSynced: 0,
          contentHash: _contentHashOf(item),
          isTombstone: isTombstone(item),
        );
      }
    }

    final ids = <String>{...localEntities.keys, ...remoteEntities.keys};
    final winners = <String, _Entity>{};
    var uploaded = 0, downloaded = 0, deleted = 0, conflicts = 0;

    for (final id in ids) {
      final l = localEntities[id];
      final r = remoteEntities[id];

      if (l == null) {
        winners[id] = r!;
        if (!r.isTombstone) downloaded++;
        continue;
      }
      if (r == null) {
        winners[id] = l;
        uploaded++;
        continue;
      }

      final sameContent = l.contentHash == r.contentHash;
      final localChanged = l.version > l.lastSynced;
      final remoteChanged = r.version > l.lastSynced;

      // 需要「裁决」的情况（统一走 ConflictResolver，两端结果必然一致）：
      //   1) 两端都改过彼此不同 → 真冲突
      //   2) 两端都「自上次同步后没动过」却内容不同 → 对方用相同版本号推了
      //      不同内容（各设备实体版本号独立计数，可能碰巧相等）。
      //      若不裁决而默认偏向本地，两端将永远无法收敛。
      // 其余情况能明确判断谁更新（localChanged != remoteChanged），无需裁决。
      final needResolve = firstChoice == null &&
          !sameContent &&
          localChanged == remoteChanged;

      _Entity winner;
      if (firstChoice == FirstSyncChoice.useLocal) {
        winner = l;
      } else if (firstChoice == FirstSyncChoice.useRemote) {
        winner = r;
      } else if (sameContent) {
        // 内容一致：采用较高版本，避免「同一份数据反复比对」（§26 结果稳定）
        winner = l.version >= r.version ? l : r;
      } else if (needResolve) {
        conflicts++;
        final resolution = resolver.resolve(local: l.json, remote: r.json);
        winner = _Entity(
          json: resolution.winner,
          version: (resolution.winner['version'] as num?)?.toInt() ??
              (identical(resolution.winner, l.json) ? l.version : r.version),
          lastSynced: 0,
          contentHash: _contentHashOf(resolution.winner),
          isTombstone: isTombstone(resolution.winner),
        );
        // §27 Keep Both：落败方另存为 xxx_conflict_yyy，不覆盖原版本
        final duplicate = resolution.duplicate;
        if (duplicate != null) {
          final dupId = entityId(duplicate);
          winners[dupId] = _Entity(
            json: duplicate,
            version: (duplicate['version'] as num?)?.toInt() ?? 1,
            lastSynced: 0,
            contentHash: _contentHashOf(duplicate),
            isTombstone: false,
          );
        }
      } else if (localChanged) {
        winner = l;
      } else {
        // 到这里必然是 remoteChanged：远端更新
        winner = r;
      }

      // 统计口径：删除优先（胜出方是墓碑且至少一方原本存活），
      // 其余按「胜出方来自哪一侧」区分上传 / 下载。
      if (winner.isTombstone) {
        if (!l.isTombstone || !r.isTombstone) deleted++;
      } else if (l.isTombstone) {
        // 本地删除被远端存活数据覆盖（复活）→ 下载
        downloaded++;
      } else if (r.isTombstone) {
        // 远端墓碑被本地存活数据覆盖（复活）→ 上传
        uploaded++;
      } else if (!sameContent) {
        if (identical(winner.json, l.json)) {
          uploaded++;
        } else if (identical(winner.json, r.json)) {
          downloaded++;
        }
      }

      winners[id] = winner;
    }

    final serialized = winners.values
        .map((e) => e.json)
        .toList()
      ..sort((a, b) => entityId(a).compareTo(entityId(b)));

    final liveItems = winners.values
        .where((e) => !e.isTombstone)
        .map((e) => e.json)
        .toList()
      ..sort((a, b) => entityId(a).compareTo(entityId(b)));

    return _CollectionOutcome(
      serialized: serialized,
      liveItems: liveItems,
      entities: winners,
      uploaded: uploaded,
      downloaded: downloaded,
      deleted: deleted,
      conflicts: conflicts,
    );
  }

  // ---------------------------------------------------------------- 远端 IO

  Future<_RemoteManifest?> _readManifest() async {
    final raw = await provider.download(SyncLayout.manifestFile);
    if (raw == null) return null;

    final bytes = await encryption.decrypt(raw);
    Map<String, dynamic> json;
    try {
      json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } catch (e) {
      // §44-19：manifest 损坏时宁可停下，也不能用本地数据覆盖云端
      throw InvalidManifestException(
        '远端 manifest.json 已损坏，为避免覆盖云端数据，本次同步已暂停。',
        cause: e,
      );
    }

    final manifest = SyncManifest.fromJson(json);
    return _RemoteManifest(manifest, await _etagOf(SyncLayout.manifestFile));
  }

  Future<_RemoteManifest> _writeManifest({
    required _RemoteManifest? remote,
    required Map<String, CollectionMetadata> collections,
    required String deviceId,
    required DateTime now,
  }) async {
    final devices = <String>{
      ...?remote?.manifest.devices,
      deviceId,
    }.toList()
      ..sort();

    var next = SyncManifest(
      deviceId: deviceId,
      updatedAt: now,
      collections: collections,
      devices: devices,
    );

    try {
      await provider.compareAndSetManifest(
        SyncLayout.manifestFile,
        await encryption.encrypt(utf8.encode(jsonEncode(next.toJson()))),
        expectedEtag: remote?.etag,
      );
      return _RemoteManifest(next, await _etagOf(SyncLayout.manifestFile));
    } on ConflictException {
      // §42：其他设备在同一时刻更新了 manifest，重新拉取后合并再写一次，
      // 绝不直接覆盖（否则设备 A 的修改会完全消失）
      final latest = await _readManifest();
      if (latest == null) rethrow;

      final merged = Map<String, CollectionMetadata>.from(
        latest.manifest.collections,
      );
      collections.forEach((name, meta) {
        final existing = merged[name];
        if (existing == null || meta.version >= existing.version) {
          merged[name] = meta;
        }
      });

      next = SyncManifest(
        deviceId: deviceId,
        updatedAt: DateTime.now(),
        collections: merged,
        devices: <String>{...latest.manifest.devices, ...devices}.toList()
          ..sort(),
      );

      await provider.compareAndSetManifest(
        SyncLayout.manifestFile,
        await encryption.encrypt(utf8.encode(jsonEncode(next.toJson()))),
        expectedEtag: latest.etag,
      );
      return _RemoteManifest(next, await _etagOf(SyncLayout.manifestFile));
    }
  }

  Future<List<Map<String, dynamic>>> _downloadCollection(String name) async {
    final raw = await provider.download(SyncLayout.dataFile(name));
    if (raw == null) return const [];

    final bytes = await encryption.decrypt(raw);
    try {
      final map = jsonDecode(utf8.decode(bytes));
      if (map is! Map) {
        throw const FormatException('集合文件根节点不是对象');
      }
      final items = map['items'];
      if (items is! List) {
        throw const FormatException('集合文件缺少 items 数组');
      }
      return items
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    } catch (e) {
      throw SerializationException(
        '远端 ${SyncLayout.collectionLabels[name] ?? name} 数据解析失败，本地数据保持不变。',
        cause: e,
      );
    }
  }

  Future<void> _uploadCollection(
    String name,
    List<Map<String, dynamic>> items,
    int version,
    String deviceId,
    DateTime now,
  ) async {
    final payload = utf8.encode(jsonEncode({
      'schemaVersion': SyncManifest.kManifestSchemaVersion,
      'collection': name,
      'deviceId': deviceId,
      'updatedAt': now.toIso8601String(),
      'version': version,
      'items': items,
    }));
    await provider.upload(
      SyncLayout.dataFile(name),
      await encryption.encrypt(payload),
      contentType: 'application/json',
    );
  }

  Future<void> _writeDeviceInfo(
    String deviceId,
    DateTime now,
    Map<String, CollectionMetadata> collections,
  ) async {
    try {
      final payload = utf8.encode(jsonEncode({
        'deviceId': deviceId,
        'platform': defaultTargetPlatform.name,
        'web': kIsWeb,
        'lastSyncAt': now.toIso8601String(),
        'collections': {
          for (final e in collections.entries)
            e.key: {'version': e.value.version, 'itemCount': e.value.itemCount},
        },
      }));
      await provider.upload(
        SyncLayout.deviceFile(deviceId),
        await encryption.encrypt(payload),
        contentType: 'application/json',
      );
    } catch (_) {
      // 设备信息只是辅助信息，失败不影响同步结果
    }
  }

  Future<String?> _etagOf(String objectKey) async {
    try {
      return (await provider.stat(objectKey))?.etag;
    } catch (_) {
      return null;
    }
  }

  // ---------------------------------------------------------------- 辅助

  static FirstSyncSituation _situationOf(bool localHasData, bool cloudHasData) {
    if (localHasData && cloudHasData) return FirstSyncSituation.both;
    if (cloudHasData) return FirstSyncSituation.cloudOnly;
    return FirstSyncSituation.localOnly;
  }

  /// §43 异常数据保护：突然「几乎全空」或「体积暴涨」都先暂停
  String? _detectAnomaly(
    SyncMetadata meta,
    Map<String, List<Map<String, dynamic>>> localRaw,
  ) {
    final totalLive =
        localRaw.values.fold<int>(0, (sum, list) => sum + list.length);
    final lastLive =
        meta.lastLiveCounts.values.fold<int>(0, (sum, v) => sum + v);

    if (lastLive >= 10 && totalLive <= (lastLive * 0.2).floor()) {
      return '检测到本地数据异常变化，为保护数据，本次同步已暂停。\n'
          '上次同步时有 $lastLive 条数据，当前只剩 $totalLive 条。\n'
          '如果这是你主动清空的结果，请点击「确认继续同步」。';
    }

    final bytes = local.approximateBytes();
    if (meta.lastTotalBytes > 4096 && bytes > meta.lastTotalBytes * 5) {
      return '检测到本地数据异常变化，为保护数据，本次同步已暂停。\n'
          '数据体积从 ${meta.lastTotalBytes ~/ 1024} KB 变为 ${bytes ~/ 1024} KB。\n'
          '请确认无误后再继续同步。';
    }
    return null;
  }

  static List<Map<String, dynamic>> _sortedPayload(
    List<Map<String, dynamic>> items,
  ) =>
      items..sort((a, b) => entityId(a).compareTo(entityId(b)));

  static String _contentHashOf(Map<String, dynamic> json) {
    if (isTombstone(json)) return hashOf({'id': entityId(json), '__deleted': true});
    return hashOf(stripSync(json));
  }

  /// 结束引擎：释放底层 HTTP 连接
  Future<void> dispose() => provider.dispose();
}

// ---------------------------------------------------------------- 内部类型

class _Entity {
  final Map<String, dynamic> json;
  final int version;
  final int lastSynced;
  final String contentHash;
  final bool isTombstone;

  const _Entity({
    required this.json,
    required this.version,
    required this.lastSynced,
    required this.contentHash,
    required this.isTombstone,
  });
}

class _CollectionOutcome {
  final List<Map<String, dynamic>> serialized;
  final List<Map<String, dynamic>> liveItems;
  final Map<String, _Entity> entities;
  final int uploaded;
  final int downloaded;
  final int deleted;
  final int conflicts;

  const _CollectionOutcome({
    required this.serialized,
    required this.liveItems,
    required this.entities,
    required this.uploaded,
    required this.downloaded,
    required this.deleted,
    required this.conflicts,
  });
}

class _RemoteManifest {
  final SyncManifest manifest;
  final String? etag;

  const _RemoteManifest(this.manifest, this.etag);
}
