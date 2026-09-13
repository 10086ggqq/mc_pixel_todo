import 'dart:convert';

import '../models/models.dart';
import '../sync/sync_exception.dart';
import 'repository.dart';

// ============ LocalRepository：同步层访问本地数据的唯一入口 ============
//
// 同步层不认识 TaskItem / Folder 等模型，只通过这里以「集合 + JSON」的形式读写，
// 这样以后加新实体、改数据结构都不会牵动同步算法。
//
// 集合划分与远端 data/*.json 一一对应（§19 / §22）：
//   folders        文件夹
//   tasks          普通任务
//   habits         每日打卡 / 习惯养成（isDaily == true 的任务）
//   focus_records  专注记录
//   achievements   成就解锁记录
//   reviews        复盘
//   comments       评论

class LocalRepository {
  LocalRepository(this.db);

  final AppDatabase db;

  // ---------- 读 ----------

  /// 内存中当前的全部存活数据（不含墓碑）
  Map<String, List<Map<String, dynamic>>> readLiveItems() => {
        'folders': db.folders.map((e) => e.toJson()).toList(),
        'tasks': db.tasks
            .where((t) => !t.isDaily)
            .map((e) => e.toJson())
            .toList(),
        'habits': db.tasks
            .where((t) => t.isDaily)
            .map((e) => e.toJson())
            .toList(),
        'focus_records': db.sessions.map((e) => e.toJson()).toList(),
        'achievements': db.achievements.map((e) => e.toJson()).toList(),
        'reviews': db.reviews.map((e) => e.toJson()).toList(),
        'comments': db.comments.map((e) => e.toJson()).toList(),
      };

  /// 本地是否完全没有任何业务数据（首次同步判定 §28）
  bool get isEmpty =>
      db.folders.isEmpty &&
      db.tasks.isEmpty &&
      db.sessions.isEmpty &&
      db.comments.isEmpty &&
      db.reviews.isEmpty &&
      db.achievements.isEmpty;

  /// 近似数据规模（字节），用于异常膨胀保护（§43）
  int approximateBytes() =>
      utf8.encode(jsonEncode(db.exportMap())).length;

  // ---------- 写 ----------

  /// 原子写入一批集合。
  ///
  /// 先把每个集合完整解析成模型对象，**全部解析成功之后**才替换内存数据，
  /// 因此任何一个集合的数据损坏都不会让本地数据处于「改了一半」的状态（§31）。
  Future<void> applyCollections(
    Map<String, List<Map<String, dynamic>>> collections,
  ) async {
    List<Folder>? folders;
    List<TaskItem>? plainTasks;
    List<TaskItem>? habits;
    List<FocusSession>? sessions;
    List<AchievementRecord>? achievements;
    List<Review>? reviews;
    List<Comment>? comments;

    // ---- 阶段一：解析（失败不落盘）----
    try {
      if (collections.containsKey('folders')) {
        folders = collections['folders']!
            .map((e) => Folder.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (collections.containsKey('tasks')) {
        plainTasks = collections['tasks']!
            .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (collections.containsKey('habits')) {
        habits = collections['habits']!
            .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (collections.containsKey('focus_records')) {
        sessions = collections['focus_records']!
            .map((e) => FocusSession.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (collections.containsKey('achievements')) {
        achievements = collections['achievements']!
            .map((e) => AchievementRecord.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (collections.containsKey('reviews')) {
        reviews = collections['reviews']!
            .map((e) => Review.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
      if (collections.containsKey('comments')) {
        comments = collections['comments']!
            .map((e) => Comment.fromJson(Map<String, dynamic>.from(e)))
            .toList();
      }
    } catch (e) {
      throw SerializationException('远端数据格式不正确，本地数据保持不变。', cause: e);
    }

    // ---- 阶段二：一次性替换 ----
    if (folders != null) db.folders = folders;
    if (sessions != null) db.sessions = sessions;
    if (achievements != null) db.achievements = achievements;
    if (reviews != null) db.reviews = reviews;
    if (comments != null) db.comments = comments;

    if (plainTasks != null || habits != null) {
      final nextTasks =
          plainTasks ?? db.tasks.where((t) => !t.isDaily).toList();
      final nextHabits = habits ?? db.tasks.where((t) => t.isDaily).toList();
      db.tasks = [...nextTasks, ...nextHabits];
    }

    await db.save();
  }

  // ---------- 同步前快照 / 失败回滚（§31） ----------

  Map<String, dynamic> createSnapshot() => db.exportMap();

  Future<void> restoreSnapshot(Map<String, dynamic> snapshot) async {
    db.applyImport(snapshot, overwrite: true);
    await db.save();
  }
}
