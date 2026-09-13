import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import '../core/palette.dart';
import '../data/local_repository.dart';
import '../data/repository.dart';
import '../models/models.dart';
import '../sync/sync_manager.dart';

// ============ 全局应用状态：Single Source of Truth ============
// 待办、四象限、统计、词云、专注记录全部读写这一份数据

enum TimerPhase { idle, running, paused }

class AppModel extends ChangeNotifier {
  final AppDatabase db = AppDatabase();

  /// 云同步管理器：本地优先，云端只作为同步对象存在
  late final SyncManager sync;

  AppModel() {
    sync = SyncManager(
      local: LocalRepository(db),
      onLocalApplied: _onRemoteApplied,
    );
    // 同步状态变化（进行中 / 成功 / 失败 / 待确认）需要驱动 UI 刷新
    sync.addListener(notifyListeners);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
  }

  Timer? _ticker;

  /// 远端数据写回本地之后：补算连续天数并刷新界面
  Future<void> _onRemoteApplied() async {
    _touchDailyStreak();
    notifyListeners();
  }

  // ---------------- 数据访问 ----------------
  List<Folder> get folders => db.folders;
  List<TaskItem> get tasks => db.tasks;
  List<FocusSession> get sessions => db.sessions;
  List<Comment> get comments => db.comments;
  List<Review> get reviews => db.reviews;
  AppSettings get settings => db.settings;

  TaskItem? taskById(String? id) =>
      id == null ? null : db.tasks.where((t) => t.id == id).firstOrNull;

  Folder? folderById(String? id) =>
      id == null ? null : db.folders.where((f) => f.id == id).firstOrNull;

  String folderNameOf(TaskItem t) => folderById(t.folderId)?.name ?? '无文件夹';

  // ---------------- 初始化 ----------------

  Future<void> load() async {
    await db.load();
    // 同步配置 / 密钥 / 增量同步元数据（只影响云同步，不动业务数据）
    await sync.load();
    _touchDailyStreak();
    notifyListeners();
    // §38 启动时同步
    unawaited(sync.syncOnAppStart());
  }

  Future<void> _save() async {
    await db.save();
    // §38 修改后同步：防抖 4 秒，避免每个字段变化都立刻上传
    sync.scheduleAutoSync();
  }

  // ---------------- 文件夹 ----------------

  Future<Folder> addFolder(String name, {int colorIndex = 5}) async {
    final f = Folder(
      id: db.newId('folder'),
      name: name,
      colorIndex: colorIndex,
      sortOrder: db.folders.length,
      createdAt: DateTime.now(),
    );
    db.folders.add(f);
    await _save();
    notifyListeners();
    return f;
  }

  Future<void> renameFolder(String id, String name, {int? colorIndex}) async {
    final f = folderById(id);
    if (f == null) return;
    f.name = name;
    if (colorIndex != null) {
      f.colorIndex = colorIndex.clamp(0, kTaskColors.length - 1);
    }
    await _save();
    notifyListeners();
  }

  Future<void> deleteFolder(String id, {bool deleteTasks = true}) async {
    db.folders.removeWhere((f) => f.id == id);
    if (deleteTasks) {
      final ids = db.tasks.where((t) => t.folderId == id).map((t) => t.id).toSet();
      _deleteTasksRecursively(ids);
    } else {
      for (final t in db.tasks.where((t) => t.folderId == id)) {
        t.folderId = null;
      }
    }
    await _save();
    notifyListeners();
  }

  // ---------------- 任务树 ----------------

  /// 某任务的直接子任务（按 sortOrder）
  List<TaskItem> childrenOf(String? parentId) {
    return db.tasks
        .where((t) => t.parentId == parentId)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  /// 文件夹下的顶层任务（parentId == null）
  List<TaskItem> topTasksOf(String? folderId) {
    return db.tasks
        .where((t) => t.folderId == folderId && t.parentId == null)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  /// 全部后代 id（含自身）
  Set<String> descendantIds(String id) {
    final result = <String>{};
    void walk(String pid) {
      for (final t in db.tasks.where((t) => t.parentId == pid)) {
        if (result.add(t.id)) walk(t.id);
      }
    }

    walk(id);
    return result;
  }

  /// 任务进度（子任务完成比例）
  (int, int) taskProgress(String id) {
    final kids = childrenOf(id);
    if (kids.isEmpty) return (0, 0);
    var done = kids.where((t) => t.isDone).length;
    for (final k in kids) {
      final sub = childrenOf(k.id);
      if (sub.isNotEmpty) {
        final (sd, st) = taskProgress(k.id);
        done += sd;
      }
    }
    return (done, descendantIds(id).length);
  }

  Future<TaskItem> addTask({
    required String title,
    String? parentId,
    String? folderId,
    String description = '',
    int colorIndex = 0,
    DateTime? dueDate,
    int estimatedMinutes = 0,
    List<String> tags = const [],
    bool isDaily = false,
    int habitTargetDays = 0,
  }) async {
    // 子任务继承父任务的文件夹
    String? fid = folderId;
    if (parentId != null) {
      fid = taskById(parentId)?.folderId;
    }
    final siblings = parentId != null ? childrenOf(parentId) : topTasksOf(fid);
    final t = TaskItem(
      id: db.newId('task'),
      parentId: parentId,
      folderId: fid,
      title: title,
      description: description,
      colorIndex: colorIndex,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      dueDate: dueDate,
      estimatedMinutes: estimatedMinutes,
      tags: tags,
      sortOrder: siblings.length,
      isDaily: isDaily,
      habitTargetDays: habitTargetDays,
    );
    db.tasks.add(t);
    await _save();
    notifyListeners();
    return t;
  }

  // ---------------- 每日打卡 / 习惯养成 ----------------

  /// 今日打卡 / 取消打卡
  Future<void> toggleCheckin(String id) async {
    final t = taskById(id);
    if (t == null || !t.isDaily) return;
    final today = TaskItem.dayKey(DateTime.now());
    if (t.checkinDates.contains(today)) {
      // 取消今日打卡（误点纠正，不扣 XP）
      t.checkinDates = t.checkinDates.where((d) => d != today).toList();
    } else {
      _checkinToday(t);
    }
    await _save();
    notifyListeners();
  }

  /// 今日打卡核心逻辑（手动打卡 / 专注自动完成共用）
  void _checkinToday(TaskItem t) {
    final today = TaskItem.dayKey(DateTime.now());
    if (t.checkinDates.contains(today)) return;
    t.checkinDates = [...t.checkinDates, today]..sort();
    awardXp(_xpForCheckin(t), '每日打卡: ${t.title}', silent: true);
    settings.comboCount++;
    if (settings.comboCount >= 5) _unlock('combo_5');
    _touchDailyStreak();
    // 习惯达成目标：自动完成并奖励
    if (t.habitAchieved && !t.isDone) {
      t
        ..status = TaskStatus.completed
        ..completedAt = DateTime.now();
      awardXp(50 + t.habitTargetDays, '习惯达成 ${t.habitTargetDays} 天: ${t.title}');
      _unlock('first_task');
    }
  }

  int _xpForCheckin(TaskItem t) => 5 + t.priority * 5;

  /// 某文件夹的当前待办数（排除已完成；每日任务今日已打卡的不计）
  int pendingCountOf(String? folderId) =>
      db.tasks.where((t) => t.folderId == folderId && t.pendingNow).length;

  /// 全部当前待办数
  int get pendingTotal => db.tasks.where((t) => t.pendingNow).length;

  /// 某文件夹的任务总数（含已完成；「显示已完成」时使用）
  int totalCountOf(String? folderId) =>
      db.tasks.where((t) => t.folderId == folderId).length;

  /// 全部任务总数（含已完成）
  int get totalTaskCount => db.tasks.length;

  Future<void> updateTask(TaskItem task) async {
    task.updatedAt = DateTime.now();
    // copyWith 产生的是新对象，必须按 id 替换列表中的旧对象，
    // 否则编辑结果（描述/颜色等）永远不会生效
    final i = db.tasks.indexWhere((t) => t.id == task.id);
    if (i >= 0) db.tasks[i] = task;
    await _save();
    notifyListeners();
  }

  void _deleteTasksRecursively(Set<String> ids) {
    final all = <String>{};
    for (final id in ids) {
      all.add(id);
      all.addAll(descendantIds(id));
    }
    // 一并删除关联的专注记录与评论
    db.sessions.removeWhere((s) => all.contains(s.taskId));
    db.comments.removeWhere(
        (c) => (c.targetType == 'task' || c.targetType == 'focus') && all.contains(c.targetId));
    db.tasks.removeWhere((t) => all.contains(t.id));
  }

  Future<void> deleteTask(String id) async {
    _deleteTasksRecursively({id});
    await _save();
    notifyListeners();
  }

  /// 完成 / 恢复任务
  Future<void> toggleTask(String id) async {
    final t = taskById(id);
    if (t == null) return;
    if (t.isDone) {
      t
        ..status = TaskStatus.active
        ..completedAt = null;
    } else {
      t
        ..status = TaskStatus.completed
        ..completedAt = DateTime.now();
      final xp = xpForTask(t);
      awardXp(xp, '完成任务: ${t.title}');
      settings.comboCount++;
      if (settings.comboCount >= 5) {
        _unlock('combo_5');
      }
      _unlock('first_task');
      if (db.tasks.where((x) => x.isDone).length >= 100) _unlock('task_100');
    }
    await _save();
    notifyListeners();
  }

  /// 批量完成 / 恢复
  Future<void> batchComplete(List<String> ids, bool done) async {
    for (final id in ids) {
      final t = taskById(id);
      if (t == null) continue;
      if (done && !t.isDone) {
        t
          ..status = TaskStatus.completed
          ..completedAt = DateTime.now();
        awardXp(xpForTask(t), '完成任务: ${t.title}', silent: true);
        settings.comboCount++;
      } else if (!done && t.isDone) {
        t
          ..status = TaskStatus.active
          ..completedAt = null;
      }
    }
    if (done && ids.length >= 5) _unlock('combo_5');
    _unlock('first_task');
    await _save();
    notifyListeners();
  }

  /// 批量删除
  Future<void> batchDelete(List<String> ids) async {
    _deleteTasksRecursively(ids.toSet());
    await _save();
    notifyListeners();
  }

  /// 批量修改颜色
  Future<void> batchSetColor(List<String> ids, int colorIndex) async {
    for (final id in ids) {
      taskById(id)?.colorIndex = colorIndex;
    }
    await _save();
    notifyListeners();
  }

  /// 批量移动（文件夹 / 父任务）
  Future<void> batchMove(List<String> ids, {String? folderId, String? parentId}) async {
    for (final id in ids) {
      final t = taskById(id);
      if (t == null) continue;
      if (folderId != null) {
        t.folderId = folderId;
        t.parentId = null;
      }
      if (parentId != null) {
        // 防止把任务移到自己的后代下
        if (descendantIds(id).contains(parentId) || id == parentId) continue;
        t.parentId = parentId;
        t.folderId = taskById(parentId)?.folderId;
      }
      t.sortOrder = childrenOf(t.parentId).length;
    }
    await _save();
    notifyListeners();
  }

  /// 把单个任务移动到目标文件夹。
  ///
  /// - [folderId] 为 null 表示移动到「无文件夹」
  /// - 移动后提升为该文件夹下的顶层任务（清空 parentId），
  ///   并排到目标文件夹顶层列表末尾
  /// - 若目标文件夹与当前所在文件夹相同，则不执行任何操作，返回 false
  ///
  /// 返回 true 表示确实发生了移动（调用方据此决定是否提示），
  /// 返回 false 表示未变更（同文件夹 / 任务不存在）。
  Future<bool> moveTaskToFolder(String id, String? folderId) async {
    final t = taskById(id);
    if (t == null) return false;

    // 已在目标文件夹，且本就是顶层：无需任何操作
    if (t.folderId == folderId && t.parentId == null) return false;

    t.folderId = folderId;
    t.parentId = null;
    t.sortOrder = topTasksOf(folderId).length;
    await _save();
    notifyListeners();
    return true;
  }

  /// 同级拖拽排序
  Future<void> reorderTask(String id, int oldIndex, int newIndex) async {
    final t = taskById(id);
    if (t == null) return;
    final siblings = childrenOf(t.parentId)
      ..removeWhere((x) => x.id == id);
    if (newIndex > oldIndex) newIndex--;
    siblings.insert(newIndex.clamp(0, siblings.length), t);
    for (var i = 0; i < siblings.length; i++) {
      siblings[i].sortOrder = i;
    }
    await _save();
    notifyListeners();
  }

  /// 修改颜色（四象限映射随颜色自动变化）
  Future<void> setTaskColor(String id, int colorIndex) async {
    final t = taskById(id);
    if (t == null) return;
    t.colorIndex = colorIndex;
    await _save();
    notifyListeners();
  }

  // ---------------- 四象限 ----------------

  /// 某象限的未完成任务（含顶层与子任务，排除已完成与今日已打卡）
  List<TaskItem> tasksInQuadrant(int quadrant) {
    return db.tasks
        .where((t) => t.pendingNow && t.quadrant == quadrant)
        .toList()
      ..sort((a, b) => b.priority.compareTo(a.priority));
  }

  /// 象限分布统计
  Map<int, int> quadrantDistribution(DateTime start, DateTime end) {
    final map = {1: 0, 2: 0, 3: 0, 4: 0};
    for (final t in db.tasks) {
      final at = t.completedAt ?? t.updatedAt;
      if (at.isAfter(start.subtract(const Duration(microseconds: 1))) &&
          at.isBefore(end.add(const Duration(days: 1))) &&
          t.isDone) {
        map[t.quadrant] = (map[t.quadrant] ?? 0) + 1;
      }
    }
    return map;
  }

  // ---------------- 计时引擎 ----------------

  TimerPhase timerPhase = TimerPhase.idle;
  TimerType timerType = TimerType.countdown;
  String? timerTaskId;
  DateTime? timerStartedAt;
  int timerPlannedSec = 0; // 倒计时总时长
  int timerElapsedSec = 0; // 已结算的有效专注秒数（不含暂停）
  DateTime? _runStart; // 当前连续运行段的墙钟起点（熄屏期间时间照走）
  bool timerJustFinished = false; // 刚结束（用于动画）
  String lastXpToast = '';

  TaskItem? get timerTask => taskById(timerTaskId);

  bool get timerActive => timerPhase != TimerPhase.idle;

  /// 有效专注秒数（含当前运行段；按墙钟计算，不受熄屏/后台暂停影响）
  int get timerElapsedNow =>
      timerElapsedSec +
      (_runStart == null
          ? 0
          : DateTime.now().difference(_runStart!).inSeconds);

  /// 把当前运行段的墙钟时间结算进 timerElapsedSec
  void _settleElapsed() {
    timerElapsedSec = timerElapsedNow;
    _runStart = null;
  }

  void _onTick() {
    if (timerPhase != TimerPhase.running) return;
    if (timerType == TimerType.countdown &&
        timerElapsedNow >= timerPlannedSec) {
      // 熄屏/后台期间到点：按计划时长结算后自动完成
      timerElapsedSec = timerPlannedSec;
      _runStart = null;
      finishTimer(completed: true, auto: true);
      return;
    }
    notifyListeners();
  }

  void startCountdown(String taskId, int minutes) {
    timerType = TimerType.countdown;
    timerTaskId = taskId;
    timerStartedAt = DateTime.now();
    timerPlannedSec = minutes * 60;
    timerElapsedSec = 0;
    _runStart = DateTime.now();
    timerPhase = TimerPhase.running;
    timerJustFinished = false;
    notifyListeners();
  }

  void startCountup(String taskId) {
    timerType = TimerType.countup;
    timerTaskId = taskId;
    timerStartedAt = DateTime.now();
    timerPlannedSec = 0;
    timerElapsedSec = 0;
    _runStart = DateTime.now();
    timerPhase = TimerPhase.running;
    timerJustFinished = false;
    notifyListeners();
  }

  void pauseTimer() {
    if (timerPhase != TimerPhase.running) return;
    _settleElapsed();
    timerPhase = TimerPhase.paused;
    notifyListeners();
  }

  void resumeTimer() {
    if (timerPhase != TimerPhase.paused) return;
    _runStart = DateTime.now();
    timerPhase = TimerPhase.running;
    notifyListeners();
  }

  /// 结束计时。completed=true 表示正常完成，false 表示放弃
  Future<void> finishTimer({required bool completed, bool auto = false, String comment = ''}) async {
    if (timerPhase == TimerPhase.idle) return;
    if (timerPhase == TimerPhase.running) _settleElapsed();
    final task = timerTask;
    final endAt = DateTime.now();

    // 忽略 5 秒内的误操作（不留垃圾记录）
    if (timerElapsedSec >= 5) {
      final session = FocusSession(
        id: db.newId('focus'),
        taskId: timerTaskId ?? '',
        taskTitle: task?.title ?? '未知任务',
        startAt: timerStartedAt ?? endAt,
        endAt: endAt,
        durationSec: timerElapsedSec,
        type: timerType,
        completed: completed,
        comment: comment,
      );
      db.sessions.add(session);

      // XP：每 5 分钟 5XP + 完整完成奖励
      final focusXp = (timerElapsedSec ~/ 300) * 5 + (completed ? 10 : 0);
      if (focusXp > 0) {
        awardXp(focusXp, '专注 ${task?.title ?? ''}');
      }
      _touchDailyStreak();
      _checkFocusAchievements();
    }

    // 专注完成 → 任务自动完成（每日任务改为自动打卡，避免被永久完成）
    if (completed && task != null && !task.isDone) {
      if (task.isDaily) {
        _checkinToday(task);
      } else {
        task
          ..status = TaskStatus.completed
          ..completedAt = DateTime.now();
        awardXp(xpForTask(task), '完成任务: ${task.title}');
        settings.comboCount++;
        if (settings.comboCount >= 5) _unlock('combo_5');
        _unlock('first_task');
        if (db.tasks.where((x) => x.isDone).length >= 100) _unlock('task_100');
      }
    }

    timerJustFinished = auto || (completed && timerElapsedSec >= 60);
    if (timerJustFinished) {
      lastXpToast = '+${(timerElapsedSec ~/ 300) * 5 + 10} XP';
    }

    timerPhase = TimerPhase.idle;
    timerTaskId = null;
    timerStartedAt = null;
    timerElapsedSec = 0;

    await _save();
    notifyListeners();
  }

  /// 倒计时剩余（按墙钟实时计算，熄屏后回来立即追上真实进度）
  int get timerRemainingSec {
    final e = timerElapsedNow;
    if (timerType == TimerType.countdown) {
      return (timerPlannedSec - e).clamp(0, timerPlannedSec);
    }
    return e;
  }

  /// 测试用：把当前运行段起点回拨，模拟熄屏/后台期间时间流逝
  @visibleForTesting
  void debugBackdateRunStart(Duration d) {
    if (_runStart != null) _runStart = _runStart!.subtract(d);
  }

  void clearJustFinished() {
    timerJustFinished = false;
    notifyListeners();
  }

  // ---------------- XP / 等级 / 成就 ----------------

  int get totalXp => settings.totalXp;
  int get level => settings.level;
  (int, int) get levelProgress => settings.levelProgress;

  int xpForTask(TaskItem t) {
    var xp = 10 + t.priority * 10; // 普通 10 / 重要最多 40
    if (childrenOf(t.id).isNotEmpty || t.estimatedMinutes >= 120) xp += 10; // 大型任务
    return xp;
  }

  void awardXp(int amount, String reason, {bool silent = false}) {
    if (amount <= 0) return;
    final beforeLevel = settings.level;
    settings.totalXp += amount;
    db.xpLog.add({
      'at': DateTime.now().toIso8601String(),
      'amount': amount,
      'reason': reason,
    });
    if (settings.level > beforeLevel) {
      lastXpToast = 'LEVEL UP! LV.${settings.level}';
    } else if (!silent) {
      lastXpToast = '+$amount XP';
    }
    if (settings.level >= 10) _unlock('level_10');
    while (db.xpLog.length > 5000) {
      db.xpLog.removeAt(0);
    }
  }

  void _unlock(String id) {
    if (db.achievements.any((a) => a.id == id)) return;
    db.achievements.add(AchievementRecord(id: id, unlockedAt: DateTime.now()));
  }

  void _checkFocusAchievements() {
    final totalSec = db.sessions.fold<int>(0, (s, e) => s + e.durationSec);
    if (totalSec >= 10 * 3600) _unlock('focus_10h');
    if (totalSec >= 50 * 3600) _unlock('focus_50h');
    if (settings.streakDays >= 7) _unlock('streak_7');
  }

  bool isAchievementUnlocked(String id) =>
      db.achievements.any((a) => a.id == id);

  /// 每日活跃连续天数
  void _touchDailyStreak() {
    final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
    if (settings.lastActiveDate == today) return;
    final yesterday = DateFormat('yyyy-MM-dd')
        .format(DateTime.now().subtract(const Duration(days: 1)));
    settings.streakDays =
        settings.lastActiveDate == yesterday ? settings.streakDays + 1 : 1;
    settings.lastActiveDate = today;
    if (settings.streakDays >= 7) _unlock('streak_7');
  }

  // ---------------- 统计 ----------------

  StatsSummary statsForRange(DateTime start, DateTime end) {
    final s = StatsSummary();
    final endExclusive = end.add(const Duration(days: 1));
    for (final t in db.tasks) {
      if (t.isDone &&
          t.completedAt != null &&
          t.completedAt!.isAfter(start.subtract(const Duration(microseconds: 1))) &&
          t.completedAt!.isBefore(endExclusive)) {
        s.tasksCompleted++;
      }
      if (t.createdAt.isAfter(start.subtract(const Duration(microseconds: 1))) &&
          t.createdAt.isBefore(endExclusive)) {
        s.tasksCreated++;
      }
    }
    for (final f in db.sessions) {
      if (f.startAt.isAfter(start.subtract(const Duration(microseconds: 1))) &&
          f.startAt.isBefore(endExclusive)) {
        s.focusSec += f.durationSec;
        s.sessions++;
        if (f.durationSec > s.maxFocusSec) s.maxFocusSec = f.durationSec;
      }
    }
    for (final x in db.xpLog) {
      final at = DateTime.tryParse(x['at'] as String? ?? '');
      if (at != null &&
          at.isAfter(start.subtract(const Duration(microseconds: 1))) &&
          at.isBefore(endExclusive)) {
        s.xpEarned += (x['amount'] as num?)?.toInt() ?? 0;
      }
    }
    s.streakDays = settings.streakDays;
    return s;
  }

  /// 每日专注时长序列（用于柱状图）
  List<(DateTime, int)> dailyFocusSeries(DateTime start, int days) {
    final result = <(DateTime, int)>[];
    for (var i = 0; i < days; i++) {
      final day = start.add(Duration(days: i));
      final next = day.add(const Duration(days: 1));
      var sec = 0;
      for (final f in db.sessions) {
        if (!f.startAt.isBefore(day) && f.startAt.isBefore(next)) {
          sec += f.durationSec;
        }
      }
      result.add((day, sec));
    }
    return result;
  }

  /// 每日完成任务序列（用于折线图）
  List<(DateTime, int)> dailyTaskSeries(DateTime start, int days) {
    final result = <(DateTime, int)>[];
    for (var i = 0; i < days; i++) {
      final day = start.add(Duration(days: i));
      final next = day.add(const Duration(days: 1));
      var n = 0;
      for (final t in db.tasks) {
        if (t.isDone &&
            t.completedAt != null &&
            !t.completedAt!.isBefore(day) &&
            t.completedAt!.isBefore(next)) {
          n++;
        }
      }
      result.add((day, n));
    }
    return result;
  }

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  DateTime weekStart(DateTime d) {
    final day = _dayStart(d);
    return day.subtract(Duration(days: day.weekday - 1));
  }

  // ---------------- 评论 / 复盘 ----------------

  List<Comment> commentsOf(String targetId) =>
      db.comments.where((c) => c.targetId == targetId).toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  Future<Comment> addComment(String targetType, String targetId, String text) async {
    final c = Comment(
      id: db.newId('cmt'),
      targetType: targetType,
      targetId: targetId,
      text: text,
      createdAt: DateTime.now(),
    );
    db.comments.add(c);
    await _save();
    notifyListeners();
    return c;
  }

  Future<void> deleteComment(String id) async {
    db.comments.removeWhere((c) => c.id == id);
    await _save();
    notifyListeners();
  }

  String dailyKey(DateTime d) => DateFormat('yyyy-MM-dd').format(d);
  String weeklyKey(DateTime d) =>
      '${d.year}-W${DateFormat('ww').format(d)}';
  String monthlyKey(DateTime d) => DateFormat('yyyy-MM').format(d);

  Review? reviewOf(String type, String dateKey) {
    for (final r in db.reviews) {
      if (r.type == type && r.dateKey == dateKey) return r;
    }
    return null;
  }

  Future<void> saveReview(String type, String dateKey, String text,
      Map<String, dynamic> snapshot) async {
    final existing = reviewOf(type, dateKey);
    if (existing != null) {
      existing
        ..text = text
        ..snapshot = snapshot
        ..updatedAt = DateTime.now();
    } else {
      db.reviews.add(Review(
        id: db.newId('review'),
        type: type,
        dateKey: dateKey,
        text: text,
        snapshot: snapshot,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      ));
    }
    if (type == 'monthly') {
      final m = DateTime.tryParse('$dateKey-01');
      if (m != null && DateTime(m.year, m.month + 1, 0).isBefore(DateTime.now())) {
        _unlock('full_month');
      }
    }
    await _save();
    notifyListeners();
  }

  // ---------------- 词云 ----------------

  /// 词频分析：拉丁词 + 中文二元组 + 标签
  List<(String, int)> wordFrequency(DateTime month) {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    final freq = <String, int>{};

    void bump(String w, [int n = 1]) {
      if (w.trim().isEmpty) return;
      freq[w] = (freq[w] ?? 0) + n;
    }

    for (final t in db.tasks) {
      if (!t.isDone || t.completedAt == null) continue;
      if (t.completedAt!.isBefore(start) || !t.completedAt!.isBefore(end)) continue;
      final title = t.title;
      // 拉丁单词 / 数字 / 常见技术词（Flutter C++ GitHub ...）
      final words =
          RegExp(r'[A-Za-z0-9#+./-]{2,}').allMatches(title).map((m) => m.group(0)!);
      for (final w in words) {
        bump(w);
      }
      // 中文二元组
      final cjkRuns = RegExp(r'[\u4e00-\u9fff]+').allMatches(title);
      for (final run in cjkRuns) {
        final s = run.group(0)!;
        if (s.length == 1) {
          bump(s);
        } else {
          for (var i = 0; i < s.length - 1; i++) {
            bump(s.substring(i, i + 2));
          }
        }
      }
      for (final tag in t.tags) {
        bump(tag, 2);
      }
    }

    final list = freq.entries.map((e) => (e.key, e.value)).toList();
    list.sort((a, b) => b.$2.compareTo(a.$2));
    return list.take(60).toList();
  }

  /// 某月是否为已结束的完整月份
  bool monthIsComplete(DateTime month) {
    return DateTime(month.year, month.month + 1, 1).isBefore(DateTime.now());
  }

  /// 某月已完成的任务数
  int completedCountInMonth(DateTime month) {
    final start = DateTime(month.year, month.month, 1);
    final end = DateTime(month.year, month.month + 1, 1);
    return db.tasks
        .where((t) =>
            t.isDone &&
            t.completedAt != null &&
            !t.completedAt!.isBefore(start) &&
            t.completedAt!.isBefore(end))
        .length;
  }

  // ---------------- 设置 ----------------

  Future<void> setThemeMode(String mode) async {
    settings.themeMode = mode;
    await _save();
    notifyListeners();
  }

  Future<void> updateSettings(void Function(AppSettings s) fn) async {
    fn(settings);
    await _save();
    notifyListeners();
  }

  // ---------------- 导入导出 ----------------

  Map<String, dynamic> exportJson() => db.exportMap();

  /// 返回导入统计预览，失败抛异常
  Map<String, int> previewImport(String content) {
    final map = db.parseImport(content);
    final data = map['data'] as Map;
    return {
      '任务': (data['tasks'] as List?)?.length ?? 0,
      '文件夹': (data['folders'] as List?)?.length ?? 0,
      '专注记录': (data['sessions'] as List?)?.length ?? 0,
      '复盘': (data['reviews'] as List?)?.length ?? 0,
      '评论': (data['comments'] as List?)?.length ?? 0,
    };
  }

  Future<void> importJson(String content, {required bool overwrite}) async {
    final map = db.parseImport(content);
    db.applyImport(map, overwrite: overwrite);
    await _save();
    if (overwrite) {
      // 本地数据被整体替换：重置同步元数据，但绝不动云端数据（§11 / §28）
      await sync.onLocalDataReplaced();
    }
    notifyListeners();
  }

  Future<void> clearAllData() async {
    db.clearAll();
    await _save();
    // 清空后下一次同步会重新询问「使用本地 / 使用云端 / 合并」，
    // 不会自动把「清空」推到云端把云端数据也删掉（§43 数据保护）
    await sync.onLocalDataReplaced();
    notifyListeners();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    sync.removeListener(notifyListeners);
    sync.dispose();
    super.dispose();
  }
}
