import 'conflict_resolver.dart';

// ============ 云同步配置模型（开发文档 §10 / §12 / §19） ============

/// 同步服务类型；以后扩展 r2 / supabase / dropbox 都不需要改同步算法
enum CloudProviderType { s3, webdav }

extension CloudProviderTypeX on CloudProviderType {
  /// 持久化用的字符串："s3" / "webdav"
  String get id => this == CloudProviderType.s3 ? 's3' : 'webdav';

  /// UI 显示名
  String get label =>
      this == CloudProviderType.s3 ? '阿里云 OSS / S3' : 'WebDAV';

  /// 切换服务时的说明文案（§29）
  String get switchHint => switch (this) {
        CloudProviderType.s3 =>
          '阿里云 OSS、AWS S3、Cloudflare R2、MinIO 等 S3 兼容存储',
        CloudProviderType.webdav => 'Nextcloud、坚果云、群晖、任意标准 WebDAV 服务器',
      };

  static CloudProviderType fromId(String? id) =>
      id == 'webdav' ? CloudProviderType.webdav : CloudProviderType.s3;
}

/// 远端目录结构 —— 两种 Provider 完全一致（§19）
class SyncLayout {
  const SyncLayout._();

  static const String manifestFile = 'manifest.json';
  static const String dataDir = 'data';
  static const String devicesDir = 'devices';

  /// 参与同步的集合，与远端 data/*.json 一一对应
  static const List<String> collections = [
    'folders',
    'tasks',
    'habits',
    'focus_records',
    'achievements',
    'reviews',
    'comments',
  ];

  static const Map<String, String> collectionLabels = {
    'folders': '文件夹',
    'tasks': '任务',
    'habits': '习惯 / 每日打卡',
    'focus_records': '专注记录',
    'achievements': '成就',
    'reviews': '复盘',
    'comments': '评论',
  };

  static String dataFile(String collection) => '$dataDir/$collection.json';

  static String deviceFile(String deviceId) => '$devicesDir/$deviceId.json';
}

/// 同步偏好设置：**只保存非敏感项**，密钥一律走 flutter_secure_storage（§13 / §39）
class SyncSettings {
  CloudProviderType activeProvider;

  /// 启动时同步（§38）
  bool autoSyncOnStart;

  /// 修改后防抖同步（3~5 秒）（§38）
  bool autoSyncOnChange;

  /// 冲突处理策略（§27）
  ConflictStrategy conflictStrategy;

  SyncSettings({
    this.activeProvider = CloudProviderType.s3,
    this.autoSyncOnStart = false,
    this.autoSyncOnChange = false,
    this.conflictStrategy = ConflictStrategy.lastWriteWins,
  });

  factory SyncSettings.fromJson(Map<String, dynamic> j) => SyncSettings(
        activeProvider: CloudProviderTypeX.fromId(j['activeProvider'] as String?),
        autoSyncOnStart: j['autoSyncOnStart'] == true,
        autoSyncOnChange: j['autoSyncOnChange'] == true,
        conflictStrategy:
            ConflictStrategyX.fromName(j['conflictStrategy'] as String?),
      );

  Map<String, dynamic> toJson() => {
        'activeProvider': activeProvider.id,
        'autoSyncOnStart': autoSyncOnStart,
        'autoSyncOnChange': autoSyncOnChange,
        'conflictStrategy': conflictStrategy.name,
      };

  SyncSettings copyWith({
    CloudProviderType? activeProvider,
    bool? autoSyncOnStart,
    bool? autoSyncOnChange,
    ConflictStrategy? conflictStrategy,
  }) =>
      SyncSettings(
        activeProvider: activeProvider ?? this.activeProvider,
        autoSyncOnStart: autoSyncOnStart ?? this.autoSyncOnStart,
        autoSyncOnChange: autoSyncOnChange ?? this.autoSyncOnChange,
        conflictStrategy: conflictStrategy ?? this.conflictStrategy,
      );
}
