import 'sync_util.dart';

// ============ 冲突处理（开发文档 §26 / §27） ============

enum ConflictStrategy {
  /// 默认：使用最新版本（version -> updatedAt -> deviceId 依次比较，结果稳定）
  lastWriteWins,

  /// 保留两个版本：落败方复制成 xxx_conflict_yyy，标题加「（冲突版本）」
  keepBoth,
}

extension ConflictStrategyX on ConflictStrategy {
  String get label => switch (this) {
        ConflictStrategy.lastWriteWins => '使用最新版本',
        ConflictStrategy.keepBoth => '保留两个版本',
      };

  static ConflictStrategy fromName(String? name) =>
      name == 'keepBoth' ? ConflictStrategy.keepBoth : ConflictStrategy.lastWriteWins;
}

class ConflictResolution {
  /// 占用原 id 的胜出实体
  final Map<String, dynamic> winner;

  /// Keep Both 时落败方的副本（新 id），否则为 null
  final Map<String, dynamic>? duplicate;

  const ConflictResolution({required this.winner, this.duplicate});

  bool get hasDuplicate => duplicate != null;
}

class ConflictResolver {
  final ConflictStrategy strategy;
  final String deviceId;

  const ConflictResolver({
    this.strategy = ConflictStrategy.lastWriteWins,
    required this.deviceId,
  });

  /// 实体级比较（§26）：
  ///   1. version 大者胜
  ///   2. version 相同比 updatedAt
  ///   3. updatedAt 相同比 deviceId —— 保证两端计算结果完全一致
  static int compare(Map<String, dynamic> a, Map<String, dynamic> b) {
    final av = (a['version'] as num?)?.toInt() ?? 0;
    final bv = (b['version'] as num?)?.toInt() ?? 0;
    if (av != bv) return av.compareTo(bv);

    final at = entityUpdatedAt(a);
    final bt = entityUpdatedAt(b);
    if (at != bt) return at.compareTo(bt);

    return (a['deviceId'] ?? '').toString().compareTo((b['deviceId'] ?? '').toString());
  }

  ConflictResolution resolve({
    required Map<String, dynamic> local,
    required Map<String, dynamic> remote,
  }) {
    final localWins = compare(local, remote) >= 0;
    final winner = localWins ? local : remote;
    final loser = localWins ? remote : local;

    if (strategy == ConflictStrategy.lastWriteWins) {
      return ConflictResolution(winner: winner);
    }

    // 墓碑不需要保留副本
    if (isTombstone(loser)) {
      return ConflictResolution(winner: winner);
    }

    final baseId = entityId(loser);
    final title = entityTitle(loser);
    final dup = deepCopy(loser);
    dup['id'] = '${baseId}_conflict_${DateTime.now().millisecondsSinceEpoch}';
    setEntityTitle(dup, '$title（冲突版本）');
    dup['deviceId'] = deviceId;
    dup['updatedAt'] = DateTime.now().toIso8601String();
    dup.remove('deletedAt');

    return ConflictResolution(winner: winner, duplicate: dup);
  }
}
