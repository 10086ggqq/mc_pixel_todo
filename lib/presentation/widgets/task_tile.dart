import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../task_routes.dart';
import '../timer/timer_dialog.dart';

// ============ 任务卡片：待办 / 四象限 共用 ============
// 单击：详情  双击：开始专注  长按/右键：操作菜单

class TaskTile extends StatelessWidget {
  final TaskItem task;
  final bool selectMode;
  final bool selected;
  final ValueChanged<String>? onSelect;
  final Widget? trailing;
  final EdgeInsets margin;

  const TaskTile({
    super.key,
    required this.task,
    this.selectMode = false,
    this.selected = false,
    this.onSelect,
    this.trailing,
    this.margin = const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  });

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = task.colorDef.color;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;

    final kids = app.childrenOf(task.id);
    final hasSubtasks = kids.isNotEmpty;
    // 当前子任务 = 最后一个未完成的直接子任务
    final pendingKids = hasSubtasks
        ? kids.where((k) => k.pendingNow).toList()
        : const <TaskItem>[];
    final currentSub = pendingKids.isNotEmpty ? pendingKids.last : null;
    var doneCount = 0;
    var totalSub = 0;
    if (hasSubtasks) {
      final (d, t) = app.taskProgress(task.id);
      doneCount = d;
      totalSub = t;
    }

    String meta = app.folderNameOf(task);
    final parent = app.taskById(task.parentId);
    if (parent != null) meta = '${parent.title} / $meta';
    if (task.dueDate != null) {
      meta += ' · ${DateFormat('MM-dd HH:mm').format(task.dueDate!)}';
    }
    // 每日打卡任务：显示连续天数与累计
    if (task.isDaily) {
      meta += ' · 连续 ${task.streakDays} 天 / 累计 ${task.checkinCount} 天';
      if (task.isHabit) meta += '（目标 ${task.habitTargetDays} 天）';
    }

    return GestureDetector(
      onTap: () {
        if (selectMode) {
          onSelect?.call(task.id);
        } else {
          showTaskDetail(context, task.id);
        }
      },
      onDoubleTap: () => showTimerPickDialog(context, task.id),
      onLongPress: () => _showActionMenu(context, app),
      onSecondaryTapDown: (d) => _showActionMenu(context, app),
      child: Container(
        margin: margin,
        decoration: BoxDecoration(
          color: isDark ? McPalette.cardDark : McPalette.card,
          border: Border.all(
            color: selected
                ? McPalette.gold
                : (isDark ? McPalette.deepslateLight : McPalette.stone),
            width: selected ? 3 : 2,
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 颜色条（参与四象限映射）
              Container(width: 6, color: color),
              // 完成复选框（像素方块）；每日打卡任务 = 今日打卡按钮
              GestureDetector(
                onTap: () {
                  if (selectMode) {
                    onSelect?.call(task.id);
                  } else if (task.isDaily && !task.isDone) {
                    app.toggleCheckin(task.id);
                  } else {
                    app.toggleTask(task.id);
                  }
                },
                child: Container(
                  margin: const EdgeInsets.all(10),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    color: (task.isDaily ? task.checkedToday : task.isDone)
                        ? McPalette.grass
                        : Colors.transparent,
                    border: Border.all(color: color, width: 2.5),
                  ),
                  child: (task.isDaily ? task.checkedToday : task.isDone)
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
              ),
              // 内容
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 8, right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (task.priority > 0) ...[
                            for (var i = 0; i < task.priority; i++)
                              const Icon(Icons.arrow_upward,
                                  size: 10, color: McPalette.danger),
                            const SizedBox(width: 4),
                          ],
                          if (task.isDaily) ...[
                            PixelTag(task.isHabit ? '习惯' : '每日',
                                McPalette.gold),
                            const SizedBox(width: 6),
                          ],
                          Expanded(
                            child: Text(
                              task.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: bodyFont(
                                size: 14,
                                weight: FontWeight.w600,
                                color: task.isDone
                                    ? sub
                                    : (isDark
                                        ? McPalette.textDark
                                        : McPalette.text),
                              ),
                            ),
                          ),
                          if (task.tags.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: PixelTag(
                                  '#${task.tags.first}', color),
                            ),
                          if (trailing != null) trailing!,
                        ],
                      ),
                      const SizedBox(height: 3),
                      // 当前子任务（最后一个未完成）：父任务卡片直显
                      if (currentSub != null) ...[
                        Text(
                          '▸ 当前：${currentSub.title}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: bodyFont(
                              size: 12, color: color, weight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                      ],
                      Text(
                        meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: bodyFont(size: 11, color: sub),
                      ),
                      if (hasSubtasks && totalSub > 0) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Expanded(
                              child: PixelProgress(
                                ratio: doneCount / totalSub,
                                height: 8,
                                color: color,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('$doneCount/$totalSub',
                                style: pixelFont(size: 8, color: sub)),
                          ],
                        ),
                      ],
                      // 习惯进度条（目标天数）
                      if (task.isHabit && !task.isDone) ...[
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            Expanded(
                              child: PixelProgress(
                                ratio:
                                    task.checkinCount / task.habitTargetDays,
                                height: 8,
                                color: McPalette.gold,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text('${task.checkinCount}/${task.habitTargetDays} 天',
                                style: pixelFont(size: 8, color: sub)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showActionMenu(BuildContext context, AppModel app) {
    final RenderBox box = context.findRenderObject() as RenderBox;
    final position = box.localToGlobal(Offset.zero);
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx + box.size.width,
        position.dy + box.size.height,
      ),
      items: [
        if (task.isDaily && !task.isDone)
          PopupMenuItem(
            value: 'checkin',
            child: Row(children: [
              const Icon(Icons.event_available, size: 18),
              const SizedBox(width: 8),
              Text(task.checkedToday ? '取消今日打卡' : '今日打卡'),
            ]),
          ),
        PopupMenuItem(
          value: 'toggle',
          child: Row(children: [
            const Icon(Icons.check_box, size: 18),
            const SizedBox(width: 8),
            Text(task.isDone ? '恢复任务' : '完成任务'),
          ]),
        ),
        const PopupMenuItem(
          value: 'timer',
          child: Row(children: [
            Icon(Icons.timer, size: 18),
            SizedBox(width: 8),
            Text('开始专注'),
          ]),
        ),
        const PopupMenuItem(
          value: 'edit',
          child: Row(children: [
            Icon(Icons.edit, size: 18),
            SizedBox(width: 8),
            Text('编辑任务'),
          ]),
        ),
        const PopupMenuItem(
          value: 'subtask',
          child: Row(children: [
            Icon(Icons.subdirectory_arrow_right, size: 18),
            SizedBox(width: 8),
            Text('添加子任务'),
          ]),
        ),
        const PopupMenuItem(
          value: 'move',
          child: Row(children: [
            Icon(Icons.drive_file_move, size: 18),
            SizedBox(width: 8),
            Text('移动到文件夹'),
          ]),
        ),
        const PopupMenuItem(
          value: 'color',
          child: Row(children: [
            Icon(Icons.palette, size: 18),
            SizedBox(width: 8),
            Text('修改颜色'),
          ]),
        ),
        const PopupMenuItem(
          value: 'delete',
          child: Row(children: [
            Icon(Icons.delete, size: 18, color: McPalette.danger),
            SizedBox(width: 8),
            Text('删除任务', style: TextStyle(color: McPalette.danger)),
          ]),
        ),
      ],
    ).then((value) {
      if (value == null) return;
      switch (value) {
        case 'checkin':
          app.toggleCheckin(task.id);
          break;
        case 'toggle':
          app.toggleTask(task.id);
          break;
        case 'timer':
          showTimerPickDialog(context, task.id);
          break;
        case 'edit':
          showTaskEditor(context, taskId: task.id);
          break;
        case 'subtask':
          showTaskEditor(context, parentId: task.id);
          break;
        case 'move':
          _moveToFolder(context, app);
          break;
        case 'color':
          _pickColor(context, app);
          break;
        case 'delete':
          _confirmDelete(context, app);
          break;
      }
    });
  }

  /// 移动到文件夹：弹像素风选择面板 → 选中目标后挪动任务。
  ///
  /// 触发方式与操作菜单一致：桌面端右键、移动端长按。
  /// 选中的目标与当前文件夹相同时不执行任何操作（面板中该项已禁用，
  /// 这里再做一次兜底判断，保证不会产生无意义的写入）。
  Future<void> _moveToFolder(BuildContext context, AppModel app) async {
    final options = <MoveFolderOption>[
      MoveFolderOption(
        id: null,
        label: '无文件夹',
        count: app.tasks.where((t) => t.folderId == null).length,
      ),
      for (final f in app.folders)
        MoveFolderOption(
          id: f.id,
          label: f.name,
          count: app.tasks.where((t) => t.folderId == f.id).length,
          color: kTaskColors[f.colorIndex.clamp(0, kTaskColors.length - 1)]
              .color,
        ),
    ];

    final result = await showMoveFolderDialog(
      context: context,
      options: options,
      currentId: task.folderId,
    );
    if (result.isCancelled) return;
    // 同文件夹兜底：不执行任何操作
    if (result.folderId == task.folderId) return;

    final moved = await app.moveTaskToFolder(task.id, result.folderId);
    if (!moved || !context.mounted) return;

    final targetName = result.folderId == null
        ? '无文件夹'
        : (app.folderById(result.folderId)?.name ?? '目标文件夹');
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('✅ 已移动到「$targetName」'),
        duration: const Duration(seconds: 2),
      ));
  }

  void _pickColor(BuildContext context, AppModel app) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showPixelDialog(
      context: context,
      title: '修改颜色',
      width: 360,
      child: StatefulBuilder(
        builder: (ctx, setState) => _ColorPickerBody(
          task: task,
          app: app,
          isDark: isDark,
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, AppModel app) {
    final childCount = app.descendantIds(task.id).length;
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor:
            Theme.of(ctx).brightness == Brightness.dark ? McPalette.cardDark : McPalette.card,
        title: Text('破坏这个方块？',
            style: bodyFont(size: 16, weight: FontWeight.bold)),
        content: Text(
          '将删除「${task.title}」${childCount > 0 ? '及其 $childCount 个子任务' : ''}，专注记录与评论将一并删除，且无法恢复。',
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
    ).then((ok) {
      if (ok == true) app.deleteTask(task.id);
    });
  }
}

class _ColorPickerBody extends StatelessWidget {
  final TaskItem task;
  final AppModel app;
  final bool isDark;
  const _ColorPickerBody({required this.task, required this.app, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '当前象限：${kQuadrantNames[task.quadrant]}',
            style: bodyFont(
                size: 12,
                color: isDark ? McPalette.textSubDark : McPalette.textSub),
          ),
          const SizedBox(height: 12),
          QuadrantColorPicker(
            selected: task.colorIndex.clamp(0, 3),
            onChanged: (i) {
              app.setTaskColor(task.id, i);
              Navigator.of(context).pop();
            },
          ),
        ],
      ),
    );
  }
}
