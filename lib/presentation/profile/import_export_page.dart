import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../services/io_service.dart';
import '../../state/app_state.dart';

// ============ 数据管理：导出 / 导入 / 批量导入 ============

class ImportExportPage extends StatefulWidget {
  final int initialTab;
  const ImportExportPage({super.key, this.initialTab = 0});

  @override
  State<ImportExportPage> createState() => _ImportExportPageState();
}

class _ImportExportPageState extends State<ImportExportPage> {
  int _tab = 0;

  // JSON 导入
  String? _importContent;
  Map<String, int>? _importPreview;
  bool _importFailed = false;
  bool _importing = false;

  // 批量导入
  final List<_PickedFile> _files = [];
  _BatchPreview? _batchPreview;
  bool _batchImporting = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialTab >= 0 && widget.initialTab <= 2) {
      _tab = widget.initialTab;
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 4),
              child: Row(
                children: [
                  PixelButton(
                    label: '返回',
                    materialIcon: Icons.arrow_back,
                    fontSize: 9,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 12),
                  Text('数据管理', style: pixelFont(size: 14)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  _tabBtn('导出', 0, isDark),
                  _tabBtn('导入', 1, isDark),
                  _tabBtn('批量导入', 2, isDark),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: switch (_tab) {
                  1 => _importSection(),
                  2 => _batchSection(),
                  _ => _exportSection(),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabBtn(String label, int index, bool isDark) {
    final sel = _tab == index;
    return PixelButton(
      label: label,
      fontSize: 10,
      color: sel
          ? McPalette.grass
          : (isDark ? McPalette.deepslateLight : McPalette.stone),
      onPressed: () => setState(() => _tab = index),
    );
  }

  // ---------- 导出 ----------

  List<Widget> _exportSection() {
    return [
      const SectionTitle('导出数据'),
      _exportRow(PxIcon.chest, 'JSON 备份', '完整备份：任务、专注记录、复盘、成就与设置',
          'json', McPalette.lavaOrange),
      const SizedBox(height: 10),
      _exportRow(PxIcon.diamond, 'CSV 表格', '适合用 Excel / WPS 打开分析',
          'csv', McPalette.accent),
      const SizedBox(height: 10),
      _exportRow(PxIcon.book, 'TXT 纯文本', '纯文本任务清单，适合快速查看与打印',
          'txt', McPalette.grass),
      const SizedBox(height: 10),
      _exportRow(PxIcon.cloud, 'Markdown', '适合导入 Obsidian、Notion 等笔记工具',
          'md', McPalette.gold),
      const SizedBox(height: 10),
      _exportRow(PxIcon.export, 'ZIP 打包', 'JSON + CSV + README 一次全部打包',
          'zip', McPalette.dirt),
    ];
  }

  Widget _exportRow(
      int icon, String title, String desc, String fmt, Color color) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return PixelCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          PixelIcon(icon: icon, size: 24, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: bodyFont(size: 14, weight: FontWeight.bold)),
                const SizedBox(height: 3),
                Text(desc, style: bodyFont(size: 11, color: sub)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PixelButton(
            label: '导出',
            pixelIcon: PxIcon.export,
            fontSize: 9,
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            onPressed: () => _export(fmt),
          ),
        ],
      ),
    );
  }

  Future<void> _export(String fmt) async {
    final app = context.read<AppModel>();
    try {
      switch (fmt) {
        case 'json':
          await IoService.saveFile(
            'mc-todo-backup.json',
            const JsonEncoder.withIndent('  ').convert(app.exportJson()),
          );
          break;
        case 'csv':
          await IoService.saveFile(
            'mc-todo-tasks.csv',
            IoService.tasksToCsv(app.tasks, app.folders),
          );
          break;
        case 'txt':
          await IoService.saveFile(
            'mc-todo-tasks.txt',
            IoService.tasksToTxt(app.tasks, app.folders, app.sessions),
          );
          break;
        case 'md':
          await IoService.saveFile(
            'mc-todo-backup.md',
            IoService.tasksToMarkdown(app.exportJson()),
          );
          break;
        case 'zip':
          await IoService.saveFile(
            'mc-todo-backup.zip',
            IoService.buildZip(app.exportJson()),
          );
          break;
      }
      _toast('✅ 已导出');
    } catch (_) {
      _toast('⚠ 导出失败，请重试');
    }
  }

  // ---------- 导入 ----------

  List<Widget> _importSection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return [
      const SectionTitle('导入数据'),
      PixelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('选择之前导出的 JSON 备份文件，预览内容后再导入。',
                style: bodyFont(size: 11, color: sub)),
            const SizedBox(height: 12),
            PixelButton(
              label: '选择文件',
              pixelIcon: PxIcon.import,
              fontSize: 10,
              onPressed: _pickImportFile,
            ),
          ],
        ),
      ),
      if (_importFailed) ...[
        const SizedBox(height: 12),
        PixelCard(
          borderColor: McPalette.danger,
          child: Row(
            children: [
              PixelIcon(
                icon: PxIcon.chest,
                size: 20,
                color: McPalette.danger,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '⚠ 这个宝箱打不开，文件格式似乎有问题',
                  style: bodyFont(
                    size: 13,
                    color: McPalette.danger,
                    weight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
      if (_importPreview != null) ...[
        const SizedBox(height: 12),
        _previewCard(),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: PixelButton(
                label: '合并导入',
                pixelIcon: PxIcon.import,
                fontSize: 12,
                minWidth: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                onPressed:
                    _importing ? null : () => _doImport(false),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PixelButton(
                label: _importing ? '导入中…' : '覆盖导入',
                fontSize: 12,
                minWidth: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 14),
                color: McPalette.danger,
                onPressed: _importing ? null : () => _doImport(true),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text('合并导入保留现有数据；覆盖导入将删除现有全部数据。',
            style: bodyFont(size: 11, color: sub)),
      ],
    ];
  }

  Widget _previewCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final p = _importPreview!;
    Widget row(String label, String unit) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Text(label, style: bodyFont(size: 13)),
              const Spacer(),
              Text(
                '${p[label] ?? 0} $unit',
                style: pixelFont(size: 10, color: McPalette.lavaOrange),
              ),
            ],
          ),
        );
    return PixelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('发现以下内容：',
              style: bodyFont(
                  size: 12,
                  color:
                      isDark ? McPalette.textSubDark : McPalette.textSub)),
          row('任务', '个'),
          row('文件夹', '个'),
          row('专注记录', '条'),
          row('复盘', '条'),
        ],
      ),
    );
  }

  Future<void> _pickImportFile() async {
    String? content;
    try {
      content =
          await IoService.pickAndReadFile(allowedExtensions: const ['json']);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importFailed = true;
        _importPreview = null;
        _importContent = null;
      });
      return;
    }
    if (content == null || !mounted) return;
    try {
      final preview = context.read<AppModel>().previewImport(content);
      setState(() {
        _importContent = content;
        _importPreview = preview;
        _importFailed = false;
      });
    } catch (_) {
      setState(() {
        _importContent = null;
        _importPreview = null;
        _importFailed = true;
      });
    }
  }

  Future<void> _doImport(bool overwrite) async {
    final content = _importContent;
    if (content == null) return;
    final app = context.read<AppModel>();

    if (overwrite) {
      final ok = await showPixelDialog<bool>(
        context: context,
        title: '⚠ 覆盖确认',
        child: const _ConfirmDialog(
          message: '覆盖将删除现有全部数据，确定继续吗？',
          confirmLabel: '覆盖导入',
        ),
      );
      if (ok != true) return;
    }

    if (!mounted) return;
    setState(() => _importing = true);
    try {
      await app.importJson(content, overwrite: overwrite);
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importContent = null;
        _importPreview = null;
      });
      _toast('✅ 导入完成');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importContent = null;
        _importPreview = null;
        _importFailed = true;
      });
      _toast('⚠ 这个宝箱打不开，文件格式似乎有问题');
    }
  }

  // ---------- 批量导入 ----------

  List<Widget> _batchSection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return [
      const SectionTitle('批量导入'),
      PixelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('支持 TXT / Markdown / CSV 任务清单，可一次选择多个文件添加到待导入列表。',
                style: bodyFont(size: 11, color: sub)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                PixelButton(
                  label: '添加文件',
                  pixelIcon: PxIcon.import,
                  fontSize: 10,
                  onPressed: _addFiles,
                ),
                if (_files.isNotEmpty)
                  PixelButton(
                    label: '解析并预览',
                    pixelIcon: PxIcon.book,
                    fontSize: 10,
                    color: McPalette.accent,
                    onPressed: _parseBatch,
                  ),
              ],
            ),
          ],
        ),
      ),
      if (_files.isNotEmpty) ...[
        const SizedBox(height: 12),
        for (var i = 0; i < _files.length; i++) ...[
          _fileRow(i),
          const SizedBox(height: 8),
        ],
      ],
      if (_batchPreview != null) ...[
        const SizedBox(height: 4),
        PixelCard(
          borderColor: McPalette.grass,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '将创建 ${_batchPreview!.folders.length} 个文件夹、'
                '${_batchPreview!.tasks.length} 个任务（含层级）',
                style: bodyFont(size: 13, weight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              PixelButton(
                label: _batchImporting ? '导入中…' : '开始导入',
                pixelIcon: PxIcon.chest,
                fontSize: 12,
                color: McPalette.grass,
                padding: const EdgeInsets.symmetric(
                    horizontal: 16, vertical: 12),
                onPressed: _batchImporting ? null : _runBatchImport,
              ),
            ],
          ),
        ),
      ],
    ];
  }

  Widget _fileRow(int index) {
    final f = _files[index];
    return PixelCard(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          PixelIcon(
            icon: PxIcon.chest,
            size: 16,
            color: McPalette.lavaOrange,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              f.name,
              overflow: TextOverflow.ellipsis,
              style: bodyFont(size: 12, weight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          PixelButton(
            label: '移除',
            fontSize: 8,
            color: McPalette.danger,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            onPressed: () => setState(() {
              _files.removeAt(index);
              _batchPreview = null;
            }),
          ),
        ],
      ),
    );
  }

  Future<void> _addFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['txt', 'md', 'csv'],
        allowMultiple: true,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final added = <_PickedFile>[];
      for (final f in result.files) {
        final bytes = f.bytes;
        if (bytes == null) continue;
        added.add(_PickedFile(
          f.name,
          utf8.decode(bytes, allowMalformed: true),
        ));
      }
      if (added.isEmpty) {
        _toast('⚠ 读取文件失败，请重试');
        return;
      }
      if (!mounted) return;
      setState(() {
        _files.addAll(added);
        _batchPreview = null;
      });
    } catch (_) {
      _toast('⚠ 选择文件失败，请重试');
    }
  }

  void _parseBatch() {
    if (_files.isEmpty) {
      _toast('⚠ 请先添加文件');
      return;
    }
    final folders = <String>{};
    final tasks = <ParsedTaskEntry>[];
    try {
      for (final f in _files) {
        final ext = f.name.contains('.')
            ? f.name.split('.').last.toLowerCase()
            : '';
        if (ext == 'csv') {
          tasks.addAll(IoService.parseCsv(f.content));
        } else {
          final parsed = IoService.parseTaskText(f.content);
          folders.addAll(parsed.folders);
          tasks.addAll(parsed.tasks);
        }
      }
    } catch (_) {
      _toast('⚠ 解析失败，请检查文件内容');
      return;
    }
    for (final t in tasks) {
      final folder = t.folder;
      if (folder != null && folder.isNotEmpty) folders.add(folder);
    }
    if (tasks.isEmpty) {
      _toast('⚠ 没有解析到任何任务');
      return;
    }
    setState(() => _batchPreview = _BatchPreview(folders.toList(), tasks));
  }

  Future<void> _runBatchImport() async {
    final preview = _batchPreview;
    if (preview == null) return;
    final app = context.read<AppModel>();
    setState(() => _batchImporting = true);
    try {
      // 1. 先创建不存在的文件夹，记录 名称 -> id 映射
      final folderIdByName = <String, String>{};
      for (final f in app.folders) {
        folderIdByName[f.name] = f.id;
      }
      for (final name in preview.folders) {
        if (folderIdByName.containsKey(name)) continue;
        final created = await app.addFolder(name);
        folderIdByName[name] = created.id;
      }

      // 2. 按顺序创建任务，父任务标题 -> id 映射
      final taskIdByTitle = <String, String>{};
      var count = 0;
      for (final e in preview.tasks) {
        String? folderId;
        if (e.folder != null && e.folder!.isNotEmpty) {
          folderId = folderIdByName[e.folder];
        }
        String? parentId;
        final parentTitle = e.parent;
        if (parentTitle != null && parentTitle.isNotEmpty) {
          parentId = taskIdByTitle['${e.folder ?? ''}|$parentTitle'] ??
              taskIdByTitle[parentTitle];
        }
        final task = await app.addTask(
          title: e.title,
          folderId: folderId,
          parentId: parentId,
        );
        taskIdByTitle['${e.folder ?? ''}|${e.title}'] = task.id;
        taskIdByTitle[e.title] = task.id;
        if (e.done) {
          await app.toggleTask(task.id);
        }
        count++;
      }

      if (!mounted) return;
      setState(() {
        _batchImporting = false;
        _files.clear();
        _batchPreview = null;
      });
      _toast('✅ 已导入 $count 个任务');
    } catch (_) {
      if (!mounted) return;
      setState(() => _batchImporting = false);
      _toast('⚠ 导入失败，请重试');
    }
  }
}

// ---------- 数据结构 ----------

class _PickedFile {
  final String name;
  final String content;
  _PickedFile(this.name, this.content);
}

class _BatchPreview {
  final List<String> folders;
  final List<ParsedTaskEntry> tasks;
  _BatchPreview(this.folders, this.tasks);
}

// ---------- 覆盖确认对话框 ----------

class _ConfirmDialog extends StatelessWidget {
  final String message;
  final String confirmLabel;
  const _ConfirmDialog({required this.message, required this.confirmLabel});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(message, style: bodyFont(size: 13, height: 1.6)),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PixelButton(
                label: '取消',
                fontSize: 9,
                color: isDark ? McPalette.deepslateLight : McPalette.stone,
                onPressed: () => Navigator.of(context).pop(false),
              ),
              const SizedBox(width: 10),
              PixelButton(
                label: confirmLabel,
                fontSize: 9,
                color: McPalette.danger,
                onPressed: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
