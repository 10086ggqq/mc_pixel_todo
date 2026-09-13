// ============ 同步结果（开发文档 §33） ============

/// 运行结果的语义分类（比 success/errorMessage 更精确，供 UI 分支）
enum SyncResultKind {
  /// 正常完成
  ok,

  /// 失败
  failed,

  /// 首次连接该服务，需要用户选择「使用本地 / 使用云端 / 合并」（§28）
  needFirstSyncDecision,

  /// 检测到本地数据异常变化，已暂停同步（§43）
  pausedByAnomaly,

  /// 已有一个同步在执行中（§30 同步锁）
  busy,
}

class SyncResult {
  final bool success;

  /// 上传的实体数量
  final int uploaded;

  /// 下载的实体数量
  final int downloaded;

  /// 删除（Tombstone 生效）的实体数量
  final int deleted;

  /// 冲突实体数量
  final int conflicts;

  final DateTime syncTime;

  /// 失败时给用户看的中文提示
  final String? errorMessage;

  /// 扩展：结果分类
  final SyncResultKind kind;

  /// 扩展：本次同步的过程说明（用于「同步详情」）
  final List<String> details;

  /// 扩展：是否发生了 Provider 首次同步
  final bool firstSync;

  const SyncResult({
    required this.success,
    this.uploaded = 0,
    this.downloaded = 0,
    this.deleted = 0,
    this.conflicts = 0,
    required this.syncTime,
    this.errorMessage,
    this.kind = SyncResultKind.ok,
    this.details = const [],
    this.firstSync = false,
  });

  factory SyncResult.failure(
    DateTime time,
    String message, {
    SyncResultKind kind = SyncResultKind.failed,
  }) =>
      SyncResult(
        success: false,
        syncTime: time,
        errorMessage: message,
        kind: kind,
      );

  factory SyncResult.busy(DateTime time) => SyncResult(
        success: false,
        syncTime: time,
        kind: SyncResultKind.busy,
      );

  /// 一次同步里到底有没有发生数据搬运
  bool get hasChanges =>
      uploaded > 0 || downloaded > 0 || deleted > 0 || conflicts > 0;

  /// 供 UI 展示的一句话摘要
  String get summary {
    if (!success) return errorMessage ?? '同步失败';
    if (!hasChanges) return '数据已是最新';
    return '上传 $uploaded · 下载 $downloaded · 删除 $deleted · 冲突 $conflicts';
  }
}

/// 累计同步统计（§35「同步统计」区块）
class SyncStats {
  int uploaded;
  int downloaded;
  int deleted;
  int conflicts;

  SyncStats({
    this.uploaded = 0,
    this.downloaded = 0,
    this.deleted = 0,
    this.conflicts = 0,
  });

  void add(SyncResult r) {
    uploaded += r.uploaded;
    downloaded += r.downloaded;
    deleted += r.deleted;
    conflicts += r.conflicts;
  }

  void reset() {
    uploaded = 0;
    downloaded = 0;
    deleted = 0;
    conflicts = 0;
  }

  factory SyncStats.fromJson(Map<String, dynamic> j) => SyncStats(
        uploaded: (j['uploaded'] as num?)?.toInt() ?? 0,
        downloaded: (j['downloaded'] as num?)?.toInt() ?? 0,
        deleted: (j['deleted'] as num?)?.toInt() ?? 0,
        conflicts: (j['conflicts'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'uploaded': uploaded,
        'downloaded': downloaded,
        'deleted': deleted,
        'conflicts': conflicts,
      };
}
