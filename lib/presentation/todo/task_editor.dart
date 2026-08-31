import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';

// ============ 任务编辑器 ============
// taskId 非空为编辑模式（预填），否则为新建
// parentId 非空为新建子任务（文件夹继承父任务）

const String _kNoFolder = '__none__'; // 下拉框「无文件夹」值

class TaskEditorPage extends StatefulWidget {
  final String? taskId;
  final String? parentId;
  final String? folderId;

  const TaskEditorPage({super.key, this.taskId, this.parentId, this.folderId});

  @override
  State<TaskEditorPage> createState() => _TaskEditorPageState();
}

class _TaskEditorPageState extends State<TaskEditorPage> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _estCtrl = TextEditingController();
  final _tagsCtrl = TextEditingController();
  final _habitCtrl = TextEditingController();

  int _colorIndex = 0;
  DateTime? _due;
  String _folderValue = _kNoFolder;
  bool _isSubtask = false;
  bool _isDaily = false;

  @override
  void initState() {
    super.initState();
    final app = context.read<AppModel>();
    final task = app.taskById(widget.taskId);
    if (task != null) {
      // 编辑模式：预填
      _titleCtrl.text = task.title;
      _descCtrl.text = task.description;
      _colorIndex = task.colorIndex.clamp(0, 3);
      _due = task.dueDate;
      _estCtrl.text =
          task.estimatedMinutes > 0 ? '${task.estimatedMinutes}' : '';
      _tagsCtrl.text = task.tags.join(',');
      _folderValue = task.folderId ?? _kNoFolder;
      _isSubtask = task.parentId != null;
      _isDaily = task.isDaily;
      if (task.habitTargetDays > 0) {
        _habitCtrl.text = '${task.habitTargetDays}';
      }
    } else {
      // 新建模式
      _colorIndex = app.settings.defaultColorIndex.clamp(0, 3);
      _isSubtask = widget.parentId != null;
      if (_isSubtask) {
        _folderValue =
            app.taskById(widget.parentId)?.folderId ?? _kNoFolder;
      } else {
        _folderValue = widget.folderId ?? _kNoFolder;
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _estCtrl.dispose();
    _tagsCtrl.dispose();
    _habitCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 注意：这里必须用 read 而不是 watch——
    // AppModel 在专注计时运行时每秒 notifyListeners，
    // watch 会让表单每秒重建，中文输入法组词中的文本被丢弃（描述“消失”的根因）
    final app = context.read<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isEdit = widget.taskId != null;
    final TaskItem? task = isEdit ? app.taskById(widget.taskId) : null;

    if (isEdit && task == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _topBar(isDark, isEdit),
              Expanded(
                child: EmptyState(
                  title: '任务不见了',
                  subtitle: '这个方块可能已经被破坏掉了',
                  buttonLabel: '返回',
                  onButton: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _topBar(isDark, isEdit),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _formCard(app, isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar(bool isDark, bool isEdit) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? McPalette.cardAltDark : McPalette.cardAlt,
        border: Border(
          bottom: BorderSide(
              color: isDark ? McPalette.deepslateLight : McPalette.stone,
              width: 2),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          PixelButton(
            label: '取消',
            fontSize: 9,
            color: isDark ? McPalette.deepslateLight : McPalette.stone,
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isEdit ? '编辑任务' : '新建任务',
              style: pixelFont(
                  size: 12,
                  color: isDark ? McPalette.textDark : McPalette.text),
            ),
          ),
          PixelButton(
            label: '保存',
            materialIcon: Icons.check,
            fontSize: 9,
            color: McPalette.grass,
            onPressed: _save,
          ),
        ],
      ),
    );
  }

  // ---------------- 表单 ----------------

  Widget _formCard(AppModel app, bool isDark) {
    final text = isDark ? McPalette.textDark : McPalette.text;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;

    // 文件夹可能已被删除，值失效时回退到「无文件夹」
    final folderValue =
        (_folderValue == _kNoFolder || app.folderById(_folderValue) != null)
            ? _folderValue
            : _kNoFolder;

    Widget label(String t) => Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 8),
          child: Text(t, style: pixelFont(size: 10, color: sub)),
        );

    return PixelCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题（必填）
          TextField(
            controller: _titleCtrl,
            maxLength: 100,
            style: bodyFont(size: 15, weight: FontWeight.w600),
            decoration: const InputDecoration(
              labelText: '标题 *',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          // 描述
          TextField(
            controller: _descCtrl,
            maxLines: 3,
            style: bodyFont(size: 13),
            decoration: const InputDecoration(labelText: '描述'),
          ),
          const SizedBox(height: 12),

          // 颜色即象限即优先级（红I紧急 黄II高 蓝III较高 绿IV普通）
          label('颜色 / 象限 / 优先级'),
          QuadrantColorPicker(
            selected: _colorIndex,
            onChanged: (i) => setState(() => _colorIndex = i),
          ),
          const SizedBox(height: 12),

          // 截止时间
          label('截止时间'),
          Row(
            children: [
              Expanded(
                child: Text(
                  _due == null
                      ? '未设置'
                      : DateFormat('yyyy-MM-dd HH:mm').format(_due!),
                  style: bodyFont(
                      size: 13,
                      color: _due == null ? sub : text,
                      weight: FontWeight.bold),
                ),
              ),
              PixelButton(
                label: '选择',
                materialIcon: Icons.event,
                fontSize: 9,
                color: isDark ? McPalette.deepslateLight : McPalette.stone,
                onPressed: _pickDue,
              ),
              if (_due != null) ...[
                const SizedBox(width: 8),
                PixelButton(
                  label: '清除',
                  materialIcon: Icons.clear,
                  fontSize: 9,
                  color: McPalette.danger,
                  onPressed: () => setState(() => _due = null),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // 预计专注分钟
          label('预计专注分钟'),
          TextField(
            controller: _estCtrl,
            keyboardType: TextInputType.number,
            maxLength: 4,
            style: bodyFont(size: 13),
            decoration: const InputDecoration(
              hintText: '例如：25',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),

          // 标签（逗号分隔）
          label('标签'),
          TextField(
            controller: _tagsCtrl,
            style: bodyFont(size: 13),
            decoration: const InputDecoration(
              hintText: '多个标签用逗号分隔，如：工作,重要',
            ),
          ),
          const SizedBox(height: 12),

          // 每日打卡 / 习惯养成
          label('打卡 / 习惯'),
          GestureDetector(
            onTap: () => setState(() => _isDaily = !_isDaily),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: _isDaily ? McPalette.grass : Colors.transparent,
                    border: Border.all(color: McPalette.grass, width: 2.5),
                  ),
                  child: _isDaily
                      ? const Icon(Icons.check,
                          size: 16, color: Colors.white)
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '每日打卡（每天做一遍）',
                    style: bodyFont(size: 13, color: text),
                  ),
                ),
              ],
            ),
          ),
          if (_isDaily) ...[
            const SizedBox(height: 10),
            TextField(
              controller: _habitCtrl,
              keyboardType: TextInputType.number,
              maxLength: 4,
              style: bodyFont(size: 13),
              decoration: const InputDecoration(
                hintText: '习惯目标天数，如 60（留空 = 无限期打卡）',
                counterText: '',
              ),
            ),
            const SizedBox(height: 2),
          ],
          const SizedBox(height: 12),

          // 所属文件夹
          label('所属文件夹'),
          if (_isSubtask)
            Text(
              '子任务将继承父任务所在的文件夹',
              style: bodyFont(size: 12, color: sub),
            )
          else
            DropdownButtonFormField<String>(
              value: folderValue,
              isExpanded: true,
              style: bodyFont(size: 13, color: text),
              decoration: const InputDecoration(),
              items: [
                DropdownMenuItem(
                  value: _kNoFolder,
                  child: const Text('无文件夹'),
                ),
                for (final f in app.folders)
                  DropdownMenuItem(value: f.id, child: Text(f.name)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _folderValue = v);
              },
            ),
        ],
      ),
    );
  }

  // ---------------- 截止时间选择 ----------------

  Future<void> _pickDue() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _due ?? now,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
      helpText: '选择日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: _due != null
          ? TimeOfDay(hour: _due!.hour, minute: _due!.minute)
          : const TimeOfDay(hour: 9, minute: 0),
      helpText: '选择时间',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (!mounted) return;
    // 取消时间选择时默认 00:00
    final t = time ?? const TimeOfDay(hour: 0, minute: 0);
    setState(() {
      _due = DateTime(date.year, date.month, date.day, t.hour, t.minute);
    });
  }

  // ---------------- 保存 ----------------

  Future<void> _save() async {
    final app = context.read<AppModel>();
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('⚠ 标题不能为空')),
      );
      return;
    }

    final desc = _descCtrl.text.trim();
    final est = int.tryParse(_estCtrl.text.trim()) ?? 0;
    final habitDays = _isDaily
        ? ((int.tryParse(_habitCtrl.text.trim()) ?? 0).clamp(0, 9999))
        : 0;
    final tags = _tagsCtrl.text
        .split(RegExp(r'[,，]'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    String? fid = _folderValue == _kNoFolder ? null : _folderValue;
    if (fid != null && app.folderById(fid) == null) fid = null;

    if (widget.taskId != null) {
      // 编辑
      final task = app.taskById(widget.taskId);
      if (task == null) return;
      await app.updateTask(task.copyWith(
        title: title,
        description: desc,
        colorIndex: _colorIndex,
        dueDate: _due,
        clearDue: _due == null,
        estimatedMinutes: est,
        tags: tags,
        folderId: fid,
        clearFolder: fid == null,
        isDaily: _isDaily,
        habitTargetDays: habitDays,
      ));
    } else {
      // 新建
      await app.addTask(
        title: title,
        parentId: widget.parentId,
        folderId: fid,
        description: desc,
        colorIndex: _colorIndex,
        dueDate: _due,
        estimatedMinutes: est,
        tags: tags,
        isDaily: _isDaily,
        habitTargetDays: habitDays,
      );
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }
}
