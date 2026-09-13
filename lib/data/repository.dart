import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

// ============ 数据仓库：本地持久化（Android / Web / Desktop 通用） ============

/// 应用版本号（与 pubspec.yaml 的 version 保持一致）。
/// 导出备份时写入 `appVersion`，便于日后排查备份来自哪个版本。
const String kAppVersion = '1.5.1';

class AppDatabase {
  static const _prefsKey = 'mc_pixel_todo_db_v1';

  // 内存中的全部数据（Single Source of Truth）
  List<Folder> folders = [];
  List<TaskItem> tasks = [];
  List<FocusSession> sessions = [];
  List<Comment> comments = [];
  List<Review> reviews = [];
  List<AchievementRecord> achievements = [];
  List<Map<String, dynamic>> xpLog = []; // {at, amount, reason}
  AppSettings settings = AppSettings();

  int _idCounter = 0;

  String newId([String prefix = 'id']) {
    _idCounter++;
    return '$prefix-${DateTime.now().millisecondsSinceEpoch}-$_idCounter';
  }

  // ---------- 加载 / 保存 ----------

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw == null || raw.isEmpty) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _loadFromMap(map);
    } catch (e) {
      // 数据损坏时保留空数据库，不崩溃
      // ignore: avoid_print
      print('数据库加载失败，使用空数据库: $e');
    }
  }

  void _loadFromMap(Map<String, dynamic> map) {
    final data = (map['data'] as Map?)?.map((k, v) => MapEntry(k.toString(), v)) ?? {};
    folders = (data['folders'] as List? ?? [])
        .map((e) => Folder.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    tasks = (data['tasks'] as List? ?? [])
        .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    sessions = (data['sessions'] as List? ?? [])
        .map((e) => FocusSession.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    comments = (data['comments'] as List? ?? [])
        .map((e) => Comment.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    reviews = (data['reviews'] as List? ?? [])
        .map((e) => Review.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    achievements = (data['achievements'] as List? ?? [])
        .map((e) => AchievementRecord.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    xpLog = (data['xpLog'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    settings = AppSettings.fromJson(
        Map<String, dynamic>.from(data['settings'] ?? {}));
  }

  Future<void> save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(exportMap()));
    } catch (e) {
      // ignore: avoid_print
      print('数据库保存失败: $e');
    }
  }

  Map<String, dynamic> exportMap({Map<String, dynamic>? dataOverride}) => {
        'schemaVersion': 1,
        'exportedAt': DateTime.now().toIso8601String(),
        'appVersion': kAppVersion,
        'data': dataOverride ??
            {
              'folders': folders.map((e) => e.toJson()).toList(),
              'tasks': tasks.map((e) => e.toJson()).toList(),
              'sessions': sessions.map((e) => e.toJson()).toList(),
              'comments': comments.map((e) => e.toJson()).toList(),
              'reviews': reviews.map((e) => e.toJson()).toList(),
              'achievements': achievements.map((e) => e.toJson()).toList(),
              'xpLog': xpLog,
              'settings': settings.toJson(),
            },
      };

  /// 解析导入的 JSON（校验 schema），失败抛异常
  Map<String, dynamic> parseImport(String content) {
    final map = jsonDecode(content) as Map<String, dynamic>;
    final data = map['data'];
    if (data is! Map) throw const FormatException('JSON 中缺少 data 字段');
    return map;
  }

  /// 导入模式：merge=合并 / overwrite=覆盖
  void applyImport(Map<String, dynamic> map, {required bool overwrite}) {
    final data =
        (map['data'] as Map).map((k, v) => MapEntry(k.toString(), v));

    if (overwrite) {
      _loadFromMap(map);
      return;
    }

    // 合并：追加（保留现有数据）
    final existingTaskIds = tasks.map((e) => e.id).toSet();
    final existingFolderIds = folders.map((e) => e.id).toSet();
    final existingReviewKeys = reviews.map((e) => '${e.type}:${e.dateKey}').toSet();

    for (final f in (data['folders'] as List? ?? [])) {
      final folder = Folder.fromJson(Map<String, dynamic>.from(f));
      if (!existingFolderIds.contains(folder.id)) {
        folders.add(folder);
      }
    }
    for (final t in (data['tasks'] as List? ?? [])) {
      final task = TaskItem.fromJson(Map<String, dynamic>.from(t));
      if (!existingTaskIds.contains(task.id)) {
        tasks.add(task);
      }
    }
    sessions.addAll((data['sessions'] as List? ?? [])
        .map((e) => FocusSession.fromJson(Map<String, dynamic>.from(e))));
    comments.addAll((data['comments'] as List? ?? [])
        .map((e) => Comment.fromJson(Map<String, dynamic>.from(e))));
    for (final r in (data['reviews'] as List? ?? [])) {
      final review = Review.fromJson(Map<String, dynamic>.from(r));
      if (!existingReviewKeys.contains('${review.type}:${review.dateKey}')) {
        reviews.add(review);
      }
    }
    achievements.addAll((data['achievements'] as List? ?? [])
        .map((e) => AchievementRecord.fromJson(Map<String, dynamic>.from(e))));
    if (data['settings'] != null) {
      final imported = AppSettings.fromJson(
          Map<String, dynamic>.from(data['settings']));
      settings
        ..themeMode = imported.themeMode
        ..userName = imported.userName;
    }
  }

  /// 清空全部数据（危险操作）
  void clearAll() {
    folders = [];
    tasks = [];
    sessions = [];
    comments = [];
    reviews = [];
    achievements = [];
    xpLog = [];
    settings = AppSettings();
  }
}
