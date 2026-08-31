import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import '../models/models.dart';

import 'web_downloader_stub.dart'
    if (dart.library.html) 'web_downloader_web.dart';

// ============ 导入导出服务：JSON / CSV / TXT / Markdown / ZIP ============

class IoService {
  // ---------- 导出内容生成 ----------

  static String tasksToCsv(List<TaskItem> tasks, List<Folder> folders) {
    final buf = StringBuffer(
        'id,标题,描述,文件夹,父任务,颜色,优先级,状态,创建时间,完成时间,截止时间,预计分钟,标签\n');
    final df = DateFormat('yyyy-MM-dd HH:mm');
    for (final t in tasks) {
      final folder =
          folders.where((f) => f.id == t.folderId).firstOrNull?.name ?? '';
      final row = [
        t.id,
        t.title,
        t.description.replaceAll('\n', ' '),
        folder,
        t.parentId ?? '',
        t.colorDef.name,
        '${t.priority}',
        t.isDone ? '已完成' : '进行中',
        df.format(t.createdAt),
        t.completedAt != null ? df.format(t.completedAt!) : '',
        t.dueDate != null ? df.format(t.dueDate!) : '',
        '${t.estimatedMinutes}',
        t.tags.join(' '),
      ];
      buf.writeln(row.map((c) => '"${c.replaceAll('"', '""')}"').join(','));
    }
    return buf.toString();
  }

  static String tasksToTxt(
      List<TaskItem> tasks, List<Folder> folders, List<FocusSession> sessions) {
    final buf = StringBuffer();
    final df = DateFormat('yyyy-MM-dd HH:mm');
    buf.writeln('===== MC Pixel Todo 数据导出 =====');
    buf.writeln('导出时间: ${df.format(DateTime.now())}');
    buf.writeln('');
    buf.writeln('===== 任务清单 =====');
    for (final f in folders) {
      buf.writeln('');
      buf.writeln('# ${f.name}');
      _writeTree(buf, tasks, null, f.id, 0);
    }
    buf.writeln('');
    buf.writeln('# 无文件夹');
    _writeTree(buf, tasks, null, null, 0);
    buf.writeln('');
    buf.writeln('===== 专注记录 =====');
    for (final s in sessions) {
      buf.writeln(
          '${s.taskTitle} | ${df.format(s.startAt)} -> ${df.format(s.endAt)} | ${s.durationSec ~/ 60}分钟 | ${s.completed ? "完成" : "中断"}');
    }
    return buf.toString();
  }

  static void _writeTree(StringBuffer buf, List<TaskItem> all, String? parentId,
      String? folderId, int depth) {
    final kids = all
        .where((t) => t.parentId == parentId && t.folderId == folderId)
        .toList()
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    for (final t in kids) {
      buf.writeln(
          '${'  ' * depth}- [${t.isDone ? 'x' : ' '}] ${t.title}${t.tags.isNotEmpty ? '  ${t.tags.map((e) => '#$e').join(' ')}' : ''}');
      _writeTree(buf, all, t.id, folderId, depth + 1);
    }
  }

  static String tasksToMarkdown(Map<String, dynamic> exportMap) {
    final data = exportMap['data'] as Map<String, dynamic>;
    final folders = (data['folders'] as List)
        .map((e) => Folder.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final tasks = (data['tasks'] as List)
        .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final sessions = (data['sessions'] as List)
        .map((e) => FocusSession.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final reviews = (data['reviews'] as List)
        .map((e) => Review.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final buf = StringBuffer();
    final df = DateFormat('yyyy-MM-dd HH:mm');
    buf.writeln('# MC Pixel Todo 数据备份');
    buf.writeln('');
    buf.writeln('- 导出时间：${df.format(DateTime.now())}');
    buf.writeln('- 任务总数：${tasks.length}');
    buf.writeln('- 已完成：${tasks.where((t) => t.isDone).length}');
    buf.writeln('- 专注记录：${sessions.length}');
    buf.writeln('');

    buf.writeln('## 任务清单');
    for (final f in folders) {
      buf.writeln('');
      buf.writeln('### 📁 ${f.name}');
      _writeTree(buf, tasks, null, f.id, 0);
    }
    buf.writeln('');
    buf.writeln('### 📁 无文件夹');
    _writeTree(buf, tasks, null, null, 0);

    buf.writeln('');
    buf.writeln('## 专注记录');
    for (final s in sessions) {
      buf.writeln(
          '- **${s.taskTitle}**：${df.format(s.startAt)} → ${df.format(s.endAt)}（${s.durationSec ~/ 60} 分钟，${s.completed ? "完成" : "中断"}）');
      if (s.comment.isNotEmpty) buf.writeln('  - 💬 ${s.comment}');
    }

    buf.writeln('');
    buf.writeln('## 复盘记录');
    for (final r in reviews) {
      buf.writeln('');
      buf.writeln(
          '### ${r.type == 'daily' ? '日复盘' : r.type == 'weekly' ? '周复盘' : '月复盘'} ${r.dateKey}');
      buf.writeln(r.text);
    }
    return buf.toString();
  }

  static Uint8List buildZip(Map<String, dynamic> exportMap,
      {String? wordCloudSvg}) {
    final archive = Archive();
    void addFile(String name, String content) {
      archive.addFile(ArchiveFile.string(name, content));
    }

    addFile('backup.json',
        const JsonEncoder.withIndent('  ').convert(exportMap));
    addFile(
        'tasks.csv',
        tasksToCsv(
            (exportMap['data']['tasks'] as List)
                .map((e) => TaskItem.fromJson(Map<String, dynamic>.from(e)))
                .toList(),
            (exportMap['data']['folders'] as List)
                .map((e) => Folder.fromJson(Map<String, dynamic>.from(e)))
                .toList()));
    addFile(
        'README.txt',
        'MC Pixel Todo 完整备份\n'
        '包含：任务、文件夹、专注记录、评论、复盘、成就、设置\n'
        '导入时请选择 backup.json\n');
    if (wordCloudSvg != null) addFile('wordcloud.svg', wordCloudSvg);
    final zip = ZipEncoder().encode(archive) ?? <int>[];
    return Uint8List.fromList(zip);
  }

  // ---------- 文件读写 ----------

  /// 选择并读取文件内容
  static Future<String?> pickAndReadFile({
    List<String> allowedExtensions = const ['json', 'txt', 'md', 'csv'],
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final f = result.files.first;
    if (f.bytes != null) return utf8.decode(f.bytes!);
    return null;
  }

  /// 保存文件：Web 触发下载 / 其他平台保存对话框
  static Future<void> saveFile(String fileName, dynamic content) async {
    if (kIsWeb) {
      final bytes = content is Uint8List
          ? content
          : Uint8List.fromList(utf8.encode(content as String));
      WebDownloader.download(fileName, bytes);
      return;
    }
    await FilePicker.platform.saveFile(
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: [fileName.split('.').last],
      bytes: content is Uint8List ? content : null,
    );
  }

  // ---------- 批量导入解析 ----------

  /// 解析 Markdown / TXT 任务清单
  /// `# 标题` -> 文件夹；`- [ ]/- [x]/- xxx` -> 任务；缩进 2 空格表示层级
  static ParsedTaskText parseTaskText(String content) {
    final folders = <String>{};
    final tasks = <ParsedTaskEntry>[];
    final lines = content.split('\n');

    final stack = <int, String?>{}; // 层级 -> 父任务标题
    String? currentFolder;
    var inTaskSection = true;

    for (final rawLine in lines) {
      final line = rawLine.replaceAll('\r', '');
      if (line.trim().isEmpty) continue;

      // Markdown 标题
      final h = RegExp(r'^#{1,3}\s+(.+)').firstMatch(line);
      if (h != null) {
        final name = h.group(1)!.trim();
        if (name.startsWith('📁')) {
          inTaskSection = true;
          currentFolder = name.replaceFirst('📁', '').trim();
          if (currentFolder.isNotEmpty) folders.add(currentFolder);
          stack.clear();
        } else if (name == '任务清单') {
          inTaskSection = true;
        } else {
          // 其他二级标题（专注记录/复盘记录）之后不再解析任务
          inTaskSection = false;
          currentFolder = null;
          stack.clear();
        }
        continue;
      }
      if (!inTaskSection) continue;

      // 列表项
      final checkbox =
          RegExp(r'^(\s*)[-*]\s+\[([ xX])\]\s*(.+)$').firstMatch(line);
      final plain = RegExp(r'^(\s*)[-*]\s+(.+)$').firstMatch(line);
      if (checkbox != null || plain != null) {
        final indent = (checkbox ?? plain)!.group(1)!.length;
        final done = checkbox != null &&
            (checkbox.group(2) == 'x' || checkbox.group(2) == 'X');
        var title = (checkbox?.group(3) ?? plain!.group(2))!.trim();
        title = title.replaceAll(RegExp(r'#[^\s#]+'), '').trim();
        if (title.isEmpty) continue;

        final level = (indent ~/ 2).clamp(0, 10);
        final parent = level > 0 ? stack[level - 1] : null;
        tasks.add(ParsedTaskEntry(
            title: title, done: done, folder: currentFolder, parent: parent));
        stack[level] = title;
        stack.removeWhere((k, v) => k > level);
      }
    }
    return ParsedTaskText(folders: folders.toList(), tasks: tasks);
  }

  /// 解析 CSV（tasksToCsv 格式）
  static List<ParsedTaskEntry> parseCsv(String content) {
    final result = <ParsedTaskEntry>[];
    final lines = content.split('\n');
    for (var i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final cells = _parseCsvLine(line);
      if (cells.length < 8) continue;
      result.add(ParsedTaskEntry(
        title: cells[1],
        done: cells[7] == '已完成',
        folder: cells[2].isEmpty ? null : cells[2],
        parent: null,
      ));
    }
    return result;
  }

  static List<String> _parseCsvLine(String line) {
    final cells = <String>[];
    var inQuotes = false;
    final buf = StringBuffer();
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        cells.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    cells.add(buf.toString());
    return cells;
  }
}

class ParsedTaskEntry {
  final String title;
  final bool done;
  final String? folder;
  final String? parent;
  ParsedTaskEntry(
      {required this.title, required this.done, this.folder, this.parent});
}

class ParsedTaskText {
  final List<String> folders;
  final List<ParsedTaskEntry> tasks;
  ParsedTaskText({required this.folders, required this.tasks});
}
