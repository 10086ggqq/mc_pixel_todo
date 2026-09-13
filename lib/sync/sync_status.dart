// ============ 同步状态（开发文档 §34） ============
// 通过 ChangeNotifier 提供给 UI

enum SyncStatus {
  /// 空闲
  idle,

  /// 同步中
  syncing,

  /// 上次同步成功
  success,

  /// 上次同步失败
  failed,

  /// 存在未处理的冲突 / 需要用户决策
  conflict,
}

extension SyncStatusX on SyncStatus {
  /// UI 展示用的中文标签
  String get label => switch (this) {
        SyncStatus.idle => '未同步',
        SyncStatus.syncing => '同步中…',
        SyncStatus.success => '已同步',
        SyncStatus.failed => '同步失败',
        SyncStatus.conflict => '待确认',
      };

  bool get isBusy => this == SyncStatus.syncing;
}
