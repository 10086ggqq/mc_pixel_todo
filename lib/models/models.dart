// ============ 数据模型层：所有数据结构的唯一定义 ============
import '../core/palette.dart';

class Folder {
  String id;
  String name;
  int colorIndex;
  int sortOrder;
  DateTime createdAt;

  Folder({
    required this.id,
    required this.name,
    this.colorIndex = 5,
    this.sortOrder = 0,
    required this.createdAt,
  });

  factory Folder.fromJson(Map<String, dynamic> j) => Folder(
        id: j['id'] as String,
        name: j['name'] as String? ?? '未命名',
        colorIndex: (j['colorIndex'] as num?)?.toInt() ?? 5,
        sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'colorIndex': colorIndex,
        'sortOrder': sortOrder,
        'createdAt': createdAt.toIso8601String(),
      };

  Folder copyWith({
    String? name,
    int? colorIndex,
    int? sortOrder,
  }) =>
      Folder(
        id: id,
        name: name ?? this.name,
        colorIndex: colorIndex ?? this.colorIndex,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt,
      );
}

/// 任务状态
enum TaskStatus { active, completed }

/// 计时类型
enum TimerType { countdown, countup }

class TaskItem {
  String id;
  String? parentId; // 父任务，null 表示顶层（属于某文件夹或无文件夹）
  String? folderId; // 所属文件夹
  String title;
  String description;
  int colorIndex; // 0-3 红 黄 蓝 绿（直接对应象限 I-IV）
  TaskStatus status;
  DateTime createdAt;
  DateTime updatedAt;
  DateTime? completedAt;
  DateTime? dueDate; // 截止时间
  int estimatedMinutes; // 预计专注分钟
  List<String> tags;
  int sortOrder;
  bool reminder; // 提醒开关
  bool isDaily; // 每日打卡（每天做一遍）
  List<String> checkinDates; // 打卡日期（yyyy-MM-dd，去重升序由写入方保证）
  int habitTargetDays; // 习惯目标天数（0 = 无目标，无限期每日打卡）

  TaskItem({
    required this.id,
    this.parentId,
    this.folderId,
    required this.title,
    this.description = '',
    this.colorIndex = 0,
    this.status = TaskStatus.active,
    required this.createdAt,
    required this.updatedAt,
    this.completedAt,
    this.dueDate,
    this.estimatedMinutes = 0,
    this.tags = const [],
    this.sortOrder = 0,
    this.reminder = false,
    this.isDaily = false,
    this.checkinDates = const [],
    this.habitTargetDays = 0,
  });

  bool get isDone => status == TaskStatus.completed;

  // ---------------- 每日打卡 / 习惯养成 ----------------

  /// 本地日期键（yyyy-MM-dd），不依赖 intl
  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String get _todayKey => dayKey(DateTime.now());

  /// 今天是否已打卡
  bool get checkedToday => checkinDates.contains(_todayKey);

  /// 累计打卡天数
  int get checkinCount => checkinDates.length;

  /// 是否为有目标的习惯（如坚持 60 天）
  bool get isHabit => isDaily && habitTargetDays > 0;

  /// 习惯是否已达成目标
  bool get habitAchieved => isHabit && checkinCount >= habitTargetDays;

  /// 连续打卡天数（截至今天；今天未打卡则从昨天往前数）
  int get streakDays {
    if (checkinDates.isEmpty) return 0;
    final set = checkinDates.toSet();
    var day = DateTime.now();
    // 今天没打卡时从昨天起算，保证断签昨天仍显示连续数
    if (!set.contains(dayKey(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    var streak = 0;
    while (set.contains(dayKey(day))) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  /// 当前是否「待办中」：未完成，且（非每日任务 或 今日未打卡）
  bool get pendingNow => !isDone && (!isDaily || !checkedToday);

  /// 旧版数据迁移：7 色(0-6) -> 4 色(0-3)
  /// 旧版默认映射：红/橙->I 黄/紫->II 绿/灰->IV 蓝->III
  static const List<int> _legacyQuadrantMap = [1, 1, 2, 4, 3, 2, 4];

  static int _migrateColorIndex(int old) {
    if (old >= 0 && old < _legacyQuadrantMap.length) {
      return _legacyQuadrantMap[old] - 1; // 象限 1-4 -> 颜色 0-3
    }
    return old.clamp(0, 3);
  }

  /// 象限由颜色直接决定：0红=I 1黄=II 2蓝=III 3绿=IV
  int get quadrant => (colorIndex + 1).clamp(1, 4);

  /// 优先级由象限派生：红I=紧急3 黄II=高2 蓝III=较高1 绿IV=普通0
  int get priority => 3 - colorIndex.clamp(0, 3);

  /// 任务颜色定义（红/黄/蓝/绿，与象限固定绑定）
  TaskColorDef get colorDef =>
      kTaskQuadrantColors[colorIndex.clamp(0, kTaskQuadrantColors.length - 1)];

  factory TaskItem.fromJson(Map<String, dynamic> j) => TaskItem(
        id: j['id'] as String,
        parentId: j['parentId'] as String?,
        folderId: j['folderId'] as String?,
        title: j['title'] as String? ?? '未命名任务',
        description: j['description'] as String? ?? '',
        colorIndex: _migrateColorIndex((j['colorIndex'] as num?)?.toInt() ?? 0),
        status: (j['status'] as num?)?.toInt() == 1
            ? TaskStatus.completed
            : TaskStatus.active,
        createdAt:
            DateTime.tryParse(j['createdAt'] as String? ?? '') ??
                DateTime.now(),
        updatedAt:
            DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
                DateTime.now(),
        completedAt: j['completedAt'] == null
            ? null
            : DateTime.tryParse(j['completedAt'] as String),
        dueDate: j['dueDate'] == null
            ? null
            : DateTime.tryParse(j['dueDate'] as String),
        estimatedMinutes: (j['estimatedMinutes'] as num?)?.toInt() ?? 0,
        tags: (j['tags'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        sortOrder: (j['sortOrder'] as num?)?.toInt() ?? 0,
        reminder: (j['reminder'] as num?)?.toInt() == 1,
        isDaily: (j['isDaily'] as num?)?.toInt() == 1,
        checkinDates: (j['checkinDates'] as List?)
                ?.map((e) => e.toString())
                .toList() ??
            const [],
        habitTargetDays: (j['habitTargetDays'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'parentId': parentId,
        'folderId': folderId,
        'title': title,
        'description': description,
        'colorIndex': colorIndex,
        'status': status.index,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'completedAt': completedAt?.toIso8601String(),
        'dueDate': dueDate?.toIso8601String(),
        'estimatedMinutes': estimatedMinutes,
        'tags': tags,
        'sortOrder': sortOrder,
        'reminder': reminder ? 1 : 0,
        'isDaily': isDaily ? 1 : 0,
        'checkinDates': checkinDates,
        'habitTargetDays': habitTargetDays,
      };

  TaskItem copyWith({
    String? parentId,
    String? folderId,
    bool clearParent = false,
    bool clearFolder = false,
    String? title,
    String? description,
    int? colorIndex,
    TaskStatus? status,
    DateTime? dueDate,
    bool clearDue = false,
    int? estimatedMinutes,
    List<String>? tags,
    int? sortOrder,
    bool? reminder,
    bool? isDaily,
    List<String>? checkinDates,
    int? habitTargetDays,
  }) =>
      TaskItem(
        id: id,
        parentId: clearParent ? null : (parentId ?? this.parentId),
        folderId: clearFolder ? null : (folderId ?? this.folderId),
        title: title ?? this.title,
        description: description ?? this.description,
        colorIndex: colorIndex ?? this.colorIndex,
        status: status ?? this.status,
        createdAt: createdAt,
        updatedAt: DateTime.now(),
        completedAt: completedAt,
        dueDate: clearDue ? null : (dueDate ?? this.dueDate),
        estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
        tags: tags ?? this.tags,
        sortOrder: sortOrder ?? this.sortOrder,
        reminder: reminder ?? this.reminder,
        isDaily: isDaily ?? this.isDaily,
        checkinDates: checkinDates ?? this.checkinDates,
        habitTargetDays: habitTargetDays ?? this.habitTargetDays,
      );
}

class FocusSession {
  String id;
  String taskId;
  String taskTitle; // 快照
  DateTime startAt;
  DateTime endAt;
  int durationSec; // 实际专注秒数（不含暂停）
  TimerType type;
  bool completed; // 是否完整完成（非放弃）
  String comment;

  FocusSession({
    required this.id,
    required this.taskId,
    required this.taskTitle,
    required this.startAt,
    required this.endAt,
    required this.durationSec,
    required this.type,
    this.completed = true,
    this.comment = '',
  });

  factory FocusSession.fromJson(Map<String, dynamic> j) => FocusSession(
        id: j['id'] as String,
        taskId: j['taskId'] as String? ?? '',
        taskTitle: j['taskTitle'] as String? ?? '',
        startAt: DateTime.tryParse(j['startAt'] as String? ?? '') ??
            DateTime.now(),
        endAt: DateTime.tryParse(j['endAt'] as String? ?? '') ??
            DateTime.now(),
        durationSec: (j['durationSec'] as num?)?.toInt() ?? 0,
        type: (j['type'] as num?)?.toInt() == 1
            ? TimerType.countup
            : TimerType.countdown,
        completed: (j['completed'] as num?)?.toInt() == 1,
        comment: j['comment'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'taskId': taskId,
        'taskTitle': taskTitle,
        'startAt': startAt.toIso8601String(),
        'endAt': endAt.toIso8601String(),
        'durationSec': durationSec,
        'type': type.index,
        'completed': completed ? 1 : 0,
        'comment': comment,
      };
}

/// 评论：可挂在任务或专注记录上
class Comment {
  String id;
  String targetType; // 'task' | 'focus'
  String targetId;
  String text;
  DateTime createdAt;

  Comment({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.text,
    required this.createdAt,
  });

  factory Comment.fromJson(Map<String, dynamic> j) => Comment(
        id: j['id'] as String,
        targetType: j['targetType'] as String? ?? 'task',
        targetId: j['targetId'] as String? ?? '',
        text: j['text'] as String? ?? '',
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'targetType': targetType,
        'targetId': targetId,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
      };
}

/// 复盘：daily / weekly / monthly
class Review {
  String id;
  String type; // 'daily' | 'weekly' | 'monthly'
  String dateKey; // 2026-08-27 | 2026-W35 | 2026-08
  String text;
  Map<String, dynamic> snapshot; // 保存时的统计快照
  DateTime createdAt;
  DateTime updatedAt;

  Review({
    required this.id,
    required this.type,
    required this.dateKey,
    required this.text,
    this.snapshot = const {},
    required this.createdAt,
    required this.updatedAt,
  });

  factory Review.fromJson(Map<String, dynamic> j) => Review(
        id: j['id'] as String,
        type: j['type'] as String? ?? 'daily',
        dateKey: j['dateKey'] as String? ?? '',
        text: j['text'] as String? ?? '',
        snapshot: (j['snapshot'] as Map?)
                ?.map((k, v) => MapEntry(k.toString(), v)) ??
            const {},
        createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ??
            DateTime.now(),
        updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'dateKey': dateKey,
        'text': text,
        'snapshot': snapshot,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };
}

/// 成就解锁记录
class AchievementRecord {
  String id; // 成就 id
  DateTime unlockedAt;

  AchievementRecord({required this.id, required this.unlockedAt});

  factory AchievementRecord.fromJson(Map<String, dynamic> j) =>
      AchievementRecord(
        id: j['id'] as String,
        unlockedAt: DateTime.tryParse(j['unlockedAt'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'unlockedAt': unlockedAt.toIso8601String()};
}

class AppSettings {
  String themeMode; // 'light' | 'dark' | 'system'
  int defaultTimerMinutes;
  int defaultColorIndex; // 0-3 红 黄 蓝 绿（即默认象限）
  bool notifications;
  String userName;
  int totalXp;
  String lastActiveDate; // yyyy-MM-dd，用于计算连续天数
  int streakDays;
  int comboCount; // 连续完成任务数

  AppSettings({
    this.themeMode = 'system',
    this.defaultTimerMinutes = 25,
    this.defaultColorIndex = 0,
    this.notifications = true,
    this.userName = '矿工',
    this.totalXp = 0,
    this.lastActiveDate = '',
    this.streakDays = 0,
    this.comboCount = 0,
  });

  int get level => xpLevel(totalXp);

  static int xpForLevel(int lv) => 100 * lv + 50 * lv * (lv - 1) ~/ 2;

  static int xpLevel(int xp) {
    int lv = 1;
    while (xp >= xpForLevel(lv + 1)) {
      lv++;
    }
    return lv;
  }

  /// 当前等级内进度
  (int, int) get levelProgress {
    final lv = level;
    final cur = xpForLevel(lv);
    final next = xpForLevel(lv + 1);
    return (totalXp - cur, next - cur);
  }

  factory AppSettings.fromJson(Map<String, dynamic> j) => AppSettings(
        themeMode: j['themeMode'] as String? ?? 'system',
        defaultTimerMinutes: (j['defaultTimerMinutes'] as num?)?.toInt() ?? 25,
        defaultColorIndex:
            ((j['defaultColorIndex'] as num?)?.toInt() ?? 0).clamp(0, 3),
        notifications: (j['notifications'] as num?)?.toInt() == 1,
        userName: j['userName'] as String? ?? '矿工',
        totalXp: (j['totalXp'] as num?)?.toInt() ?? 0,
        lastActiveDate: j['lastActiveDate'] as String? ?? '',
        streakDays: (j['streakDays'] as num?)?.toInt() ?? 0,
        comboCount: (j['comboCount'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode,
        'defaultTimerMinutes': defaultTimerMinutes,
        'defaultColorIndex': defaultColorIndex,
        'notifications': notifications ? 1 : 0,
        'userName': userName,
        'totalXp': totalXp,
        'lastActiveDate': lastActiveDate,
        'streakDays': streakDays,
        'comboCount': comboCount,
      };
}

/// 成就定义（静态）
class AchievementDef {
  final String id;
  final String name;
  final String desc;
  final int icon; // 像素图标编号
  const AchievementDef(this.id, this.name, this.desc, this.icon);
}

const List<AchievementDef> kAchievements = [
  AchievementDef('first_task', '石镐新手', '完成第一个任务', 0),
  AchievementDef('focus_10h', '红石工程师', '累计专注 10 小时', 1),
  AchievementDef('task_100', '钻石矿工', '累计完成 100 个任务', 2),
  AchievementDef('streak_7', '下界远征', '连续专注 7 天', 3),
  AchievementDef('full_month', '满月记录', '完成一个完整月份的数据复盘', 4),
  AchievementDef('level_10', '附魔大师', '达到 LV.10', 5),
  AchievementDef('combo_5', '连锁挖矿', '连续完成 5 个任务', 6),
  AchievementDef('focus_50h', '末影行者', '累计专注 50 小时', 7),
];

/// 统计结果
class StatsSummary {
  int tasksCompleted;
  int tasksCreated;
  int focusSec;
  int sessions;
  int xpEarned;
  int maxFocusSec;
  int streakDays;

  StatsSummary({
    this.tasksCompleted = 0,
    this.tasksCreated = 0,
    this.focusSec = 0,
    this.sessions = 0,
    this.xpEarned = 0,
    this.maxFocusSec = 0,
    this.streakDays = 0,
  });

  String get focusText {
    final h = focusSec ~/ 3600;
    final m = (focusSec % 3600) ~/ 60;
    if (h > 0) return '$h小时$m分钟';
    if (m > 0) return '$m分钟';
    return '$focusSec秒';
  }
}

/// 任务颜色定义使用 core/palette.dart 中的 kTaskColors
