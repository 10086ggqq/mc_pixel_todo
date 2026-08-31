import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../task_routes.dart';
import '../widgets/task_tile.dart';

// ============ 待办主页 ============
// 问候 + 今日统计 / 文件夹导航（宽屏侧栏、窄屏横向滚动）
// 无限层级任务树（默认折叠、同级拖拽排序）/ 批量操作

class TodoPage extends StatefulWidget {
  const TodoPage({super.key});

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  static const _kAll = '__all__'; // 「全部」视图
  static const _kNone = '__none__'; // 「无文件夹」视图
  static const _kNoFolder = '__none__'; // 移动对话框里的「无文件夹」值

  /// master 面板条目统一宽度：与顶部「已完成 · 隐藏」按钮对齐
  static const double _masterItemW = 140;

  String _selectedFolder = _kAll;
  final Set<String> _expanded = {}; // 已展开的任务 id
  bool _showCompleted = false;
  bool _selectMode = false;
  final Set<String> _selected = {}; // 批量选中的任务 id

  // ---------------- 视图数据 ----------------

  /// 当前视图对应的文件夹 id（null = 全部 / 无文件夹）
  String? get _folderId =>
      (_selectedFolder == _kAll || _selectedFolder == _kNone)
          ? null
          : _selectedFolder;

  /// 当前视图的顶层任务列表
  List<TaskItem> _topTasks(AppModel app) {
    if (_selectedFolder == _kNone) return app.topTasksOf(null);
    if (_selectedFolder != _kAll) return app.topTasksOf(_selectedFolder);
    // 「全部」：直接取 childrenOf(null)（全部顶层任务，按全局 sortOrder），
    // 保证与 reorderTask 的兄弟列表顺序一致，拖拽换算才准确
    return app.childrenOf(null);
  }

  List<TaskItem> _visible(List<TaskItem> tasks) =>
      _showCompleted ? tasks : tasks.where((t) => t.pendingNow).toList();

  // ---------------- 页面骨架 ----------------

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWide = MediaQuery.of(context).size.width >= 900;
    final now = DateTime.now();
    final today = app.statsForRange(now, now);
    final top = _visible(_topTasks(app));

    final taskArea = top.isEmpty
        ? EmptyState(
            title: '世界还是空的',
            subtitle: '创建你的第一个任务吧',
            buttonLabel: '+ 放置第一个方块',
            onButton: () => showTaskEditor(context, folderId: _folderId),
            pixelIcon: PxIcon.sword,
          )
        : SingleChildScrollView(
            padding: const EdgeInsets.only(top: 4, bottom: 24),
            child: _taskList(app, top, 0),
          );

    final content = isWide
        ? Row(
            children: [
              _folderRail(app, isDark),
              const VerticalDivider(
                  width: 2, thickness: 2, color: Colors.black26),
              Expanded(child: taskArea),
            ],
          )
        : Column(
            children: [
              _folderStrip(app, isDark),
              Expanded(child: taskArea),
            ],
          );

    return Scaffold(
      floatingActionButton: _selectMode
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showTaskEditor(context, folderId: _folderId),
              icon: const Icon(Icons.add, color: Colors.white),
              label: Text(
                '新建任务',
                style: bodyFont(
                    size: 14, color: Colors.white, weight: FontWeight.bold),
              ),
              backgroundColor:
                  isDark ? McPalette.lavaOrange : McPalette.grass,
              shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.zero),
            ),
      body: SafeArea(
        child: Column(
          children: [
            _header(app, today, isDark),
            Expanded(child: content),
            if (_selectMode) _batchBar(app, isDark),
          ],
        ),
      ),
    );
  }

  /// 顶部：问候 + 今日统计 + 显示已完成 / 批量按钮
  Widget _header(AppModel app, StatsSummary today, bool isDark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(
                icon: PxIcon.sword,
                size: 18,
                color: isDark ? McPalette.lavaOrange : McPalette.accent,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '今天，准备挖掉哪些任务？',
                  style: pixelFont(
                      size: 12,
                      color: isDark ? McPalette.textDark : McPalette.text),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: StatChip(
                    label: '完成',
                    value: '${today.tasksCompleted}/${app.tasks.length}'),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: StatChip(
                    label: '今日 XP',
                    value: '${today.xpEarned} XP',
                    valueColor: McPalette.xpGreen),
              ),
              const SizedBox(width: 8),
              Expanded(
                  child:
                      StatChip(label: '专注时长', value: today.focusText)),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // 与下方 master 面板（含其左右内边距）同宽，形成统一的对齐列
              SizedBox(
                width: _masterItemW + 20,
                child: PixelButton(
                  label: _showCompleted ? '已完成 · 显示' : '已完成 · 隐藏',
                  materialIcon: Icons.visibility,
                  fontSize: 9,
                  color: _showCompleted ? McPalette.grass : McPalette.stone,
                  onPressed: () =>
                      setState(() => _showCompleted = !_showCompleted),
                ),
              ),
              const Spacer(),
              PixelButton(
                label: _selectMode ? '退出批量' : '批量',
                materialIcon: Icons.checklist,
                fontSize: 9,
                color: _selectMode ? McPalette.danger : McPalette.accent,
                onPressed: () => setState(() {
                  _selectMode = !_selectMode;
                  if (!_selectMode) _selected.clear();
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- 文件夹导航 ----------------

  List<Widget> _folderChips(AppModel app, bool isDark,
      {required bool vertical}) {
    // 隐藏已完成：只数待办；显示已完成：数全部（待办 + 已完成）
    int countOf(String? fid) =>
        _showCompleted ? app.totalCountOf(fid) : app.pendingCountOf(fid);
    return [
      _folderChip(
        app,
        isDark,
        id: _kAll,
        label: '全部',
        count: _showCompleted ? app.totalTaskCount : app.pendingTotal,
        menu: false,
        vertical: vertical,
      ),
      _folderChip(
        app,
        isDark,
        id: _kNone,
        label: '无文件夹',
        count: countOf(null),
        menu: false,
        vertical: vertical,
      ),
      for (final f in app.folders)
        _folderChip(
          app,
          isDark,
          id: f.id,
          label: f.name,
          count: countOf(f.id),
          menu: true,
          vertical: vertical,
          colorIndex: f.colorIndex,
        ),
    ];
  }

  Widget _folderChip(
    AppModel app,
    bool isDark, {
    required String id,
    required String label,
    required int count,
    required bool menu,
    required bool vertical,
    int? colorIndex,
  }) {
    final selected = _selectedFolder == id;
    Color? dot;
    if (colorIndex != null) {
      final ci = colorIndex.clamp(0, kTaskColors.length - 1);
      dot = kTaskColors[ci].color;
    }
    final bg = selected
        ? (isDark ? McPalette.deepslateLight : McPalette.grass)
        : (isDark ? McPalette.cardDark : McPalette.card);
    final fg =
        selected ? Colors.white : (isDark ? McPalette.textDark : McPalette.text);
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;

    return Builder(
      builder: (chipCtx) => GestureDetector(
        onTap: () => setState(() {
          _selectedFolder = id;
          _selected.clear();
        }),
        onLongPress: menu ? () => _folderMenu(chipCtx, id) : null,
        onSecondaryTapDown:
            menu ? (_) => _folderMenu(chipCtx, id) : null,
        child: Container(
          // 竖直（master 面板）：统一条目宽度；横向：由 Wrap 控制间距
          width: vertical ? _masterItemW : null,
          margin: vertical
              ? const EdgeInsets.symmetric(horizontal: 16, vertical: 4)
              : EdgeInsets.zero,
          padding: vertical
              ? const EdgeInsets.symmetric(horizontal: 12, vertical: 10)
              : const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(
              color: selected
                  ? McPalette.gold
                  : (isDark ? McPalette.deepslateLight : McPalette.stone),
              width: selected ? 3 : 2,
            ),
          ),
          child: vertical
              ? Row(
                  children: [
                    if (dot != null) ...[
                      Container(width: 10, height: 10, color: dot),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bodyFont(
                          size: 13,
                          color: fg,
                          weight: selected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('$count',
                        style: pixelFont(size: 9, color: selected ? Colors.white : sub)),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (dot != null) ...[
                      Container(width: 10, height: 10, color: dot),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      label,
                      maxLines: 1,
                      style: bodyFont(
                        size: 13,
                        color: fg,
                        weight: selected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text('$count', style: pixelFont(size: 9, color: sub)),
                  ],
                ),
        ),
      ),
    );
  }

  /// 窄屏：文件夹流式换行标签条。
  /// 不用横向滚动——文件夹过多时自动换行，「新建文件夹」永远可见。
  Widget _folderStrip(AppModel app, bool isDark) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? McPalette.cardAltDark : McPalette.cardAlt,
        border: Border(
          bottom: BorderSide(
              color: isDark ? McPalette.deepslateLight : McPalette.stone,
              width: 2),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          ..._folderChips(app, isDark, vertical: false),
          _newFolderButton(isDark),
        ],
      ),
    );
  }

  /// 宽屏：左侧竖直文件夹栏（master 面板）。
  /// 宽度刚好容纳统一条目：_masterItemW + 左右 padding 各 16，无多余空间。
  Widget _folderRail(AppModel app, bool isDark) {
    return Container(
      width: _masterItemW + 32,
      color: isDark ? McPalette.cardAltDark : McPalette.cardAlt,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 0),
            child: Row(
              children: [
                PixelIcon(
                  icon: PxIcon.chest,
                  size: 16,
                  color: isDark ? McPalette.lavaOrange : McPalette.dirtDark,
                ),
                const SizedBox(width: 8),
                Text('文件夹',
                    style: pixelFont(
                        size: 11,
                        color:
                            isDark ? McPalette.textDark : McPalette.text)),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: _folderChips(app, isDark, vertical: true),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: SizedBox(
              width: _masterItemW,
              child: PixelButton(
                label: '+ 新建文件夹',
                pixelIcon: PxIcon.chest,
                fontSize: 9,
                color: isDark ? McPalette.deepslateLight : McPalette.dirt,
                onPressed: _newFolderDialog,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _newFolderButton(bool isDark) {
    return GestureDetector(
      onTap: _newFolderDialog,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: isDark ? McPalette.obsidian : McPalette.dirt,
          border: Border.all(
              color: isDark ? McPalette.lavaOrange : McPalette.dirtDark,
              width: 2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Text('新建文件夹', style: bodyFont(size: 12, color: Colors.white)),
          ],
        ),
      ),
    );
  }

  // ---------------- 文件夹操作 ----------------

  void _folderMenu(BuildContext chipCtx, String folderId) {
    final app = context.read<AppModel>();
    final folder = app.folderById(folderId);
    if (folder == null) return;
    final RenderBox box = chipCtx.findRenderObject() as RenderBox;
    final pos = box.localToGlobal(Offset.zero);
    showMenu<String>(
      context: chipCtx,
      position: RelativeRect.fromLTRB(
        pos.dx,
        pos.dy + box.size.height,
        pos.dx + box.size.width,
        pos.dy + box.size.height + 48,
      ),
      items: [
        const PopupMenuItem(
          value: 'rename',
          child: Row(children: [
            Icon(Icons.edit, size: 18),
            SizedBox(width: 8),
            Text('重命名'),
          ]),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: Row(children: [
            Icon(Icons.delete, size: 18, color: McPalette.danger),
            SizedBox(width: 8),
            Text('删除文件夹',
                style: TextStyle(color: McPalette.danger)),
          ]),
        ),
      ],
    ).then((v) {
      if (v == 'rename') _renameFolderDialog(folder);
      if (v == 'delete') _deleteFolderDialog(folder);
    });
  }

  Future<void> _newFolderDialog() async {
    final ctrl = TextEditingController();
    final app = context.read<AppModel>();
    var folderColor = 5; // 默认紫色
    await showPixelDialog(
      context: context,
      title: '新建文件夹',
      width: 360,
      child: StatefulBuilder(
        builder: (ctx, setDialogState) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                maxLength: 20,
                style: bodyFont(size: 14),
                decoration: const InputDecoration(
                    labelText: '文件夹名称', counterText: ''),
              ),
              const SizedBox(height: 12),
              Text('颜色（仅用于区分文件夹，与象限无关）',
                  style: bodyFont(
                      size: 11,
                      color: Theme.of(ctx).brightness == Brightness.dark
                          ? McPalette.textSubDark
                          : McPalette.textSub)),
              const SizedBox(height: 8),
              ColorPickerRow(
                selected: folderColor,
                onChanged: (i) => setDialogState(() => folderColor = i),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  PixelButton(
                    label: '取消',
                    fontSize: 10,
                    color: McPalette.stone,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(width: 12),
                  PixelButton(
                    label: '创建',
                    fontSize: 10,
                    color: McPalette.grass,
                    onPressed: () {
                      final name = ctrl.text.trim();
                      if (name.isEmpty) return;
                      app.addFolder(name, colorIndex: folderColor);
                      Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _renameFolderDialog(Folder folder) async {
    final ctrl = TextEditingController(text: folder.name);
    final app = context.read<AppModel>();
    var folderColor =
        folder.colorIndex.clamp(0, kTaskColors.length - 1);
    await showPixelDialog(
      context: context,
      title: '编辑文件夹',
      width: 360,
      child: StatefulBuilder(
        builder: (ctx, setDialogState) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: ctrl,
                autofocus: true,
                maxLength: 20,
                style: bodyFont(size: 14),
                decoration: const InputDecoration(
                    labelText: '文件夹名称', counterText: ''),
              ),
              const SizedBox(height: 12),
              Text('颜色（仅用于区分文件夹，与象限无关）',
                  style: bodyFont(
                      size: 11,
                      color: Theme.of(ctx).brightness == Brightness.dark
                          ? McPalette.textSubDark
                          : McPalette.textSub)),
              const SizedBox(height: 8),
              ColorPickerRow(
                selected: folderColor,
                onChanged: (i) => setDialogState(() => folderColor = i),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  PixelButton(
                    label: '取消',
                    fontSize: 10,
                    color: McPalette.stone,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(width: 12),
                  PixelButton(
                    label: '保存',
                    fontSize: 10,
                    color: McPalette.grass,
                    onPressed: () {
                      final name = ctrl.text.trim();
                      if (name.isEmpty) return;
                      app.renameFolder(folder.id, name,
                          colorIndex: folderColor);
                      Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    ctrl.dispose();
  }

  Future<void> _deleteFolderDialog(Folder folder) async {
    final app = context.read<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final taskCount =
        app.tasks.where((t) => t.folderId == folder.id).length;
    var deleteTasks = true;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialog) => AlertDialog(
          backgroundColor:
              isDark ? McPalette.cardDark : McPalette.card,
          title: Text('删除文件夹？',
              style: bodyFont(size: 16, weight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('将删除「${folder.name}」。', style: bodyFont(size: 13)),
              if (taskCount > 0) ...[
                const SizedBox(height: 8),
                Text('文件夹内有 $taskCount 个任务。',
                    style: bodyFont(size: 12, color: sub)),
                CheckboxListTile(
                  value: deleteTasks,
                  onChanged: (v) =>
                      setDialog(() => deleteTasks = v ?? false),
                  title: Text('连同任务一起删除',
                      style: bodyFont(size: 13)),
                  activeColor: McPalette.danger,
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                ),
                Text(
                  deleteTasks ? '任务及其子任务、专注记录、评论将被一并删除。' : '任务会保留，并移动到「无文件夹」。',
                  style: bodyFont(size: 11, color: sub),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('删除',
                  style: TextStyle(color: McPalette.danger)),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await app.deleteFolder(folder.id, deleteTasks: deleteTasks);
    if (!mounted) return;
    setState(() {
      if (_selectedFolder == folder.id) _selectedFolder = _kAll;
    });
  }

  // ---------------- 任务树 ----------------

  Widget _taskList(AppModel app, List<TaskItem> siblings, int depth) {
    if (siblings.isEmpty) return const SizedBox.shrink();
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      buildDefaultDragHandles: false,
      itemCount: siblings.length,
      onReorder: (oldIndex, newIndex) =>
          _reorder(app, siblings, oldIndex, newIndex),
      itemBuilder: (context, index) =>
          _taskNode(app, siblings[index], depth, index),
    );
  }

  Widget _taskNode(AppModel app, TaskItem task, int depth, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final children = _visible(app.childrenOf(task.id));
    final expanded = _expanded.contains(task.id);

    // 顶层父任务：折叠时以「最后一个未完成子任务」作为封面显示；
    // 展开后其余子任务在上、父任务（含进度条）排最下面
    if (depth == 0 && children.isNotEmpty) {
      final pending = children.where((c) => c.pendingNow).toList();
      if (pending.isNotEmpty) {
        final cover = pending.last;
        final others = children.where((c) => c.id != cover.id).toList();
        final coverKids = _visible(app.childrenOf(cover.id));
        return Column(
          key: ValueKey(task.id),
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 封面行：最后一个未完成子任务（拖拽手柄拖动整个父任务组）
            Row(
              children: [
                Expanded(
                  child: TaskTile(
                    task: cover,
                    selectMode: _selectMode,
                    selected: _selected.contains(cover.id),
                    onSelect: _toggleSelect,
                    margin: const EdgeInsets.fromLTRB(8, 4, 0, 4),
                    trailing: _expandArrow(task.id, expanded, sub),
                  ),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 12),
                    child: Icon(Icons.drag_indicator, size: 20, color: sub),
                  ),
                ),
              ],
            ),
            if (expanded) ...[
              if (coverKids.isNotEmpty)
                _taskList(app, coverKids, depth + 1),
              _taskList(app, others, depth + 1),
              // 父任务卡（进度条）排最下面
              Row(
                children: [
                  Expanded(
                    child: TaskTile(
                      task: task,
                      selectMode: _selectMode,
                      selected: _selected.contains(task.id),
                      onSelect: _toggleSelect,
                      margin: const EdgeInsets.fromLTRB(8, 4, 0, 4),
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 12),
                      child: Icon(Icons.drag_indicator, size: 20, color: sub),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      }
    }

    return Column(
      key: ValueKey(task.id),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: TaskTile(
                task: task,
                selectMode: _selectMode,
                selected: _selected.contains(task.id),
                onSelect: _toggleSelect,
                margin: EdgeInsets.fromLTRB(8 + depth * 24.0, 4, 0, 4),
                trailing: children.isNotEmpty
                    ? _expandArrow(task.id, expanded, sub)
                    : null,
              ),
            ),
            // 同级拖拽排序手柄（每个层级各自独立，只能与同级交换位置）
            ReorderableDragStartListener(
              index: index,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                child: Icon(Icons.drag_indicator, size: 20, color: sub),
              ),
            ),
          ],
        ),
        if (expanded) _taskList(app, children, depth + 1),
      ],
    );
  }

  Widget _expandArrow(String id, bool expanded, Color color) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        if (expanded) {
          _expanded.remove(id);
        } else {
          _expanded.add(id);
        }
      }),
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Icon(
          expanded ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
          size: 20,
          color: color,
        ),
      ),
    );
  }

  /// 同级拖拽排序。
  /// reorderTask 的兄弟列表是 childrenOf(parentId)（可能包含被
  /// 「隐藏已完成」过滤掉的任务），而可见列表只是它的一个子序列，
  /// 因此先把可见落点换算成完整兄弟列表中的插入位置 pos，
  /// 再以 (pos, pos) 传入——两者相等可跳过 reorderTask 内部的
  /// newIndex > oldIndex 偏移修正，直接插入到目标位置。
  void _reorder(AppModel app, List<TaskItem> visible, int oldIndex,
      int newIndex) {
    if (oldIndex < 0 || oldIndex >= visible.length) return;
    final moved = visible[oldIndex];

    // 拖拽后在「可见列表」中的落点（去掉自身）
    var eff = newIndex > oldIndex ? newIndex - 1 : newIndex;
    if (eff < 0) eff = 0;
    if (eff > visible.length - 1) eff = visible.length - 1;
    final afterRemove = [...visible]..removeAt(oldIndex);
    final anchor = eff < afterRemove.length ? afterRemove[eff] : null;

    // 完整兄弟列表（不含自身）中的插入位置
    final full = app.childrenOf(moved.parentId)
      ..removeWhere((t) => t.id == moved.id);
    var pos = anchor == null
        ? full.length
        : full.indexWhere((t) => t.id == anchor.id);
    if (pos < 0) pos = full.length;

    app.reorderTask(moved.id, pos, pos);
  }

  void _toggleSelect(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  // ---------------- 批量模式 ----------------

  Widget _batchBar(AppModel app, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? McPalette.deepslate : McPalette.dirt,
        border: Border(
            top: BorderSide(color: Colors.black38, width: 3)),
      ),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '已选中 ${_selected.length} 个任务',
              style: pixelFont(size: 10, color: Colors.white),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                PixelButton(
                  label: '完成',
                  materialIcon: Icons.check,
                  fontSize: 9,
                  color: McPalette.grass,
                  onPressed: _selected.isEmpty
                      ? null
                      : () => _batchComplete(app, true),
                ),
                PixelButton(
                  label: '恢复',
                  materialIcon: Icons.restart_alt,
                  fontSize: 9,
                  color: McPalette.gold,
                  onPressed: _selected.isEmpty
                      ? null
                      : () => _batchComplete(app, false),
                ),
                PixelButton(
                  label: '删除',
                  materialIcon: Icons.delete,
                  fontSize: 9,
                  color: McPalette.danger,
                  onPressed:
                      _selected.isEmpty ? null : () => _batchDelete(app),
                ),
                PixelButton(
                  label: '改色',
                  materialIcon: Icons.palette,
                  fontSize: 9,
                  color: McPalette.accent,
                  onPressed:
                      _selected.isEmpty ? null : () => _batchColor(app),
                ),
                PixelButton(
                  label: '移动',
                  materialIcon: Icons.drive_file_move,
                  fontSize: 9,
                  color: isDark
                      ? McPalette.deepslateLight
                      : McPalette.woodDark,
                  onPressed:
                      _selected.isEmpty ? null : () => _batchMove(app),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _batchComplete(AppModel app, bool done) async {
    final ids = _selected.toList();
    await app.batchComplete(ids, done);
    if (!mounted) return;
    setState(() => _selected.clear());
  }

  Future<void> _batchDelete(AppModel app) async {
    final ids = _selected.toList();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            isDark ? McPalette.cardDark : McPalette.card,
        title: Text('破坏选中的方块？',
            style: bodyFont(size: 16, weight: FontWeight.bold)),
        content: Text(
          '将删除 ${ids.length} 个任务及其全部子任务、专注记录与评论，且无法恢复。',
          style: bodyFont(size: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除',
                style: TextStyle(color: McPalette.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await app.batchDelete(ids);
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _selectMode = false;
    });
  }

  Future<void> _batchColor(AppModel app) async {
    final ids = _selected.toList();
    final first = app.taskById(ids.first);
    await showPixelDialog(
      context: context,
      title: '批量改色',
      width: 360,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: QuadrantColorPicker(
          selected: first?.colorIndex.clamp(0, 3) ?? 0,
          onChanged: (i) {
            app.batchSetColor(ids, i);
            Navigator.of(context).pop();
          },
        ),
      ),
    );
    if (!mounted) return;
    setState(() => _selected.clear());
  }

  Future<void> _batchMove(AppModel app) async {
    final ids = _selected.toList();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await showPixelDialog<String>(
      context: context,
      title: '移动到文件夹',
      width: 360,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _moveOption(app, isDark, value: _kNoFolder, label: '无文件夹'),
            for (final f in app.folders)
              _moveOption(app, isDark,
                  value: f.id, label: f.name, colorIndex: f.colorIndex),
          ],
        ),
      ),
    );
    if (result == null) return;

    if (result == _kNoFolder) {
      // 移动到「无文件夹」：清除文件夹并提升为顶层任务
      for (final id in ids) {
        final t = app.taskById(id);
        if (t == null) continue;
        await app.updateTask(
            t.copyWith(clearFolder: true, clearParent: true));
        if (!mounted) return;
      }
    } else {
      await app.batchMove(ids, folderId: result);
    }
    if (!mounted) return;
    setState(() => _selected.clear());
  }

  Widget _moveOption(AppModel app, bool isDark,
      {required String value, required String label, int? colorIndex}) {
    Color? dot;
    if (colorIndex != null) {
      final ci = colorIndex.clamp(0, kTaskColors.length - 1);
      dot = kTaskColors[ci].color;
    }
    final count = value == _kNoFolder
        ? app.tasks.where((t) => t.folderId == null).length
        : app.tasks.where((t) => t.folderId == value).length;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return GestureDetector(
      onTap: () => Navigator.of(context).pop(value),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? McPalette.cardAltDark : McPalette.cardAlt,
          border: Border.all(
              color: isDark
                  ? McPalette.deepslateLight
                  : McPalette.stoneDark,
              width: 2),
        ),
        child: Row(
          children: [
            if (dot != null) ...[
              Container(width: 10, height: 10, color: dot),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: bodyFont(size: 13)),
            ),
            Text('$count', style: pixelFont(size: 9, color: sub)),
          ],
        ),
      ),
    );
  }
}
