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
import '../widgets/task_tile.dart';

// ============ 任务详情页 ============
// 基本信息 / 子任务 / 专注历史 / 评论（按日期分组，长按删除）

const List<String> _kPriorityNames = ['普通', '较高', '高', '紧急'];

class TaskDetailPage extends StatefulWidget {
  final String taskId;

  const TaskDetailPage({super.key, required this.taskId});

  @override
  State<TaskDetailPage> createState() => _TaskDetailPageState();
}

class _TaskDetailPageState extends State<TaskDetailPage> {
  final _commentCtrl = TextEditingController();

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  /// 秒数 -> 「X小时Y分钟」
  String _fmtFocus(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    if (h > 0) return '$h小时$m分钟';
    if (m > 0) return '$m分钟';
    return '$sec秒';
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final task = app.taskById(widget.taskId);

    if (task == null) {
      return Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _topBar(isDark),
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

    final sessions = app.sessions
        .where((s) => s.taskId == task.id)
        .toList()
      ..sort((a, b) => b.startAt.compareTo(a.startAt));
    final totalFocusSec =
        sessions.fold<int>(0, (sum, s) => sum + s.durationSec);
    final comments = app.commentsOf(task.id);
    final children = app.childrenOf(task.id);
    final parent = app.taskById(task.parentId);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _topBar(isDark),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _headerCard(app, task, isDark),
                    const SizedBox(height: 16),
                    _infoCard(app, task, isDark, parent, totalFocusSec),
                    const SizedBox(height: 16),
                    _subtaskSection(app, task, children, isDark),
                    const SizedBox(height: 16),
                    _focusSection(sessions, isDark),
                    const SizedBox(height: 16),
                    _commentSection(comments, isDark),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
            _commentInputBar(app, task, isDark),
          ],
        ),
      ),
    );
  }

  // ---------------- 顶栏 ----------------

  Widget _topBar(bool isDark) {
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
            label: '返回',
            materialIcon: Icons.arrow_back,
            fontSize: 9,
            color: isDark ? McPalette.deepslateLight : McPalette.stone,
            onPressed: () => Navigator.of(context).pop(),
          ),
          const SizedBox(width: 12),
          Text(
            '任务详情',
            style: pixelFont(
                size: 12, color: isDark ? McPalette.textDark : McPalette.text),
          ),
        ],
      ),
    );
  }

  // ---------------- 概览卡片 ----------------

  Widget _headerCard(AppModel app, TaskItem task, bool isDark) {
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final color = task.colorDef.color;

    return PixelCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 颜色块
              Container(width: 18, height: 18, color: color),
              const SizedBox(width: 10),
              PixelTag(task.isDone ? '已完成' : '进行中',
                  task.isDone ? McPalette.grass : McPalette.accent),
              if (task.isDaily && !task.isDone && task.checkedToday) ...[
                const SizedBox(width: 8),
                const PixelTag('今日已打卡', McPalette.grass),
              ],
              const Spacer(),
              Text(task.colorDef.name,
                  style: bodyFont(size: 11, color: sub)),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            task.title,
            style: bodyFont(
              size: 19,
              weight: FontWeight.bold,
              color: isDark ? McPalette.textDark : McPalette.text,
            ),
          ),
          if (task.description.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(task.description, style: bodyFont(size: 13, color: sub)),
          ],
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (task.isDaily && !task.isDone)
                PixelButton(
                  label: task.checkedToday ? '取消今日打卡' : '今日打卡',
                  materialIcon: Icons.event_available,
                  fontSize: 10,
                  color: task.checkedToday
                      ? McPalette.stone
                      : McPalette.grass,
                  onPressed: () => app.toggleCheckin(task.id),
                ),
              PixelButton(
                label: '开始专注',
                pixelIcon: PxIcon.pickaxe,
                fontSize: 10,
                color: McPalette.grass,
                onPressed: () => showTimerPickDialog(context, task.id),
              ),
              PixelButton(
                label: '编辑',
                materialIcon: Icons.edit,
                fontSize: 10,
                color: isDark ? McPalette.deepslateLight : McPalette.stone,
                onPressed: () => showTaskEditor(context, taskId: task.id),
              ),
              PixelButton(
                label: task.isDone ? '恢复任务' : '完成任务',
                materialIcon: task.isDone ? Icons.restart_alt : Icons.check,
                fontSize: 10,
                color: McPalette.gold,
                onPressed: () => app.toggleTask(task.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ---------------- 信息卡片 ----------------

  Widget _infoCard(
      AppModel app, TaskItem task, bool isDark, TaskItem? parent, int totalSec) {
    final text = isDark ? McPalette.textDark : McPalette.text;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final color = task.colorDef.color;
    final overdue = task.dueDate != null &&
        task.dueDate!.isBefore(DateTime.now()) &&
        !task.isDone;

    return PixelCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Column(
        children: [
          _infoRow('所属文件夹',
              Text(app.folderNameOf(task), style: bodyFont(size: 13))),
          const PixelDivider(),
          _infoRow(
            '父任务',
            parent != null
                ? GestureDetector(
                    onTap: () => showTaskDetail(context, parent.id),
                    child: Text(parent.title,
                        style: bodyFont(
                            size: 13,
                            color: McPalette.accent,
                            weight: FontWeight.bold)),
                  )
                : Text('无', style: bodyFont(size: 13, color: sub)),
          ),
          const PixelDivider(),
          _infoRow(
            '截止时间',
            task.dueDate != null
                ? Text(
                    DateFormat('yyyy-MM-dd HH:mm').format(task.dueDate!) +
                        (overdue ? '（已逾期）' : ''),
                    style: bodyFont(
                        size: 13, color: overdue ? McPalette.danger : text),
                  )
                : Text('未设置', style: bodyFont(size: 13, color: sub)),
          ),
          const PixelDivider(),
          _infoRow('优先级', Text(_kPriorityNames[task.priority],
              style: bodyFont(size: 13))),
          const PixelDivider(),
          _infoRow(
            '预计专注',
            task.estimatedMinutes > 0
                ? Text('${task.estimatedMinutes} 分钟',
                    style: bodyFont(size: 13))
                : Text('未设置', style: bodyFont(size: 13, color: sub)),
          ),
          const PixelDivider(),
          _infoRow('实际专注',
              Text(_fmtFocus(totalSec), style: bodyFont(size: 13))),
          if (task.isDaily) ...[
            const PixelDivider(),
            _infoRow(
              '打卡',
              Text(
                task.isHabit
                    ? '连续 ${task.streakDays} 天 · 累计 ${task.checkinCount}/${task.habitTargetDays} 天'
                    : '连续 ${task.streakDays} 天 · 累计 ${task.checkinCount} 天',
                style: bodyFont(
                    size: 13,
                    color: task.checkedToday ? McPalette.grass : text,
                    weight: task.checkedToday ? FontWeight.bold : FontWeight.normal),
              ),
            ),
          ],
          const PixelDivider(),
          _infoRow(
            '标签',
            task.tags.isEmpty
                ? Text('无', style: bodyFont(size: 13, color: sub))
                : Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in task.tags) PixelTag('#$tag', color),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, Widget value) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 90,
            child: Text(label, style: bodyFont(size: 12, color: sub)),
          ),
          Expanded(child: value),
        ],
      ),
    );
  }

  // ---------------- 子任务 ----------------

  Widget _subtaskSection(
      AppModel app, TaskItem task, List<TaskItem> children, bool isDark) {
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: SectionTitle('子任务 (${children.length})')),
            PixelButton(
              label: '+ 添加子任务',
              materialIcon: Icons.subdirectory_arrow_right,
              fontSize: 9,
              color: isDark ? McPalette.deepslateLight : McPalette.wood,
              onPressed: () => showTaskEditor(context, parentId: task.id),
            ),
          ],
        ),
        if (children.isEmpty)
          PixelCard(
            child: Text('暂无子任务，点击右上角「+ 添加子任务」拆解它',
                style: bodyFont(size: 12, color: sub)),
          )
        else
          for (final c in children) TaskTile(task: c),
      ],
    );
  }

  // ---------------- 专注历史 ----------------

  Widget _focusSection(List<FocusSession> sessions, bool isDark) {
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle('专注历史 (${sessions.length})'),
        if (sessions.isEmpty)
          PixelCard(
            child: Text('暂无专注记录，点击「开始专注」开始挖矿吧',
                style: bodyFont(size: 12, color: sub)),
          )
        else
          for (final s in sessions) _sessionCard(s, isDark),
      ],
    );
  }

  Widget _sessionCard(FocusSession s, bool isDark) {
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return PixelCard(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(icon: PxIcon.clock, size: 14, color: McPalette.lavaOrange),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${DateFormat('MM-dd HH:mm').format(s.startAt)}'
                  ' ~ ${DateFormat('MM-dd HH:mm').format(s.endAt)}',
                  style: bodyFont(size: 12, weight: FontWeight.bold),
                ),
              ),
              PixelTag(_fmtFocus(s.durationSec), McPalette.accent),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(s.type == TimerType.countdown ? '倒计时' : '正计时',
                  style: bodyFont(size: 11, color: sub)),
              const SizedBox(width: 12),
              Text(
                s.completed ? '完整完成' : '中途放弃',
                style: bodyFont(
                  size: 11,
                  weight: FontWeight.bold,
                  color: s.completed ? McPalette.grass : McPalette.danger,
                ),
              ),
            ],
          ),
          if (s.comment.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(s.comment, style: bodyFont(size: 12, color: sub)),
          ],
        ],
      ),
    );
  }

  // ---------------- 评论 ----------------

  Widget _commentSection(List<Comment> comments, bool isDark) {
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    if (comments.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionTitle('评论 (0)'),
          PixelCard(
            child: Text('暂无评论，在下方输入框写下第一条吧',
                style: bodyFont(size: 12, color: sub)),
          ),
        ],
      );
    }

    // commentsOf 已按创建时间倒序，按日期分组
    final groups = <String, List<Comment>>{};
    for (final c in comments) {
      final key = DateFormat('yyyy-MM-dd').format(c.createdAt);
      groups.putIfAbsent(key, () => []).add(c);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle('评论 (${comments.length})'),
        for (final entry in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(_dateLabel(entry.key),
                style: pixelFont(size: 9, color: sub)),
          ),
          for (final c in entry.value) _commentTile(c, isDark),
        ],
      ],
    );
  }

  String _dateLabel(String key) {
    final now = DateTime.now();
    final today = DateFormat('yyyy-MM-dd').format(now);
    final yesterday =
        DateFormat('yyyy-MM-dd').format(now.subtract(const Duration(days: 1)));
    if (key == today) return '今天';
    if (key == yesterday) return '昨天';
    return key;
  }

  Widget _commentTile(Comment c, bool isDark) {
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return GestureDetector(
      onLongPress: () => _confirmDeleteComment(c),
      child: PixelCard(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PixelIcon(
                    icon: PxIcon.bubble, size: 12, color: McPalette.lavaOrange),
                const SizedBox(width: 8),
                Text(DateFormat('HH:mm').format(c.createdAt),
                    style: pixelFont(size: 9, color: sub)),
              ],
            ),
            const SizedBox(height: 6),
            Text(c.text, style: bodyFont(size: 13)),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteComment(Comment c) async {
    final app = context.read<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? McPalette.cardDark : McPalette.card,
        title: Text('删除这条评论？',
            style: bodyFont(size: 16, weight: FontWeight.bold)),
        content: Text(c.text,
            maxLines: 3, overflow: TextOverflow.ellipsis, style: bodyFont(size: 13)),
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
    await app.deleteComment(c.id);
  }

  // ---------------- 评论输入 ----------------

  Widget _commentInputBar(AppModel app, TaskItem task, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? McPalette.cardAltDark : McPalette.cardAlt,
        border: Border(
          top: BorderSide(
              color: isDark ? McPalette.deepslateLight : McPalette.stone,
              width: 2),
        ),
      ),
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _commentCtrl,
              style: bodyFont(size: 13),
              decoration: const InputDecoration(
                hintText: '写点想法、进度或吐槽…',
                isDense: true,
              ),
              onSubmitted: (_) => _sendComment(app, task),
            ),
          ),
          const SizedBox(width: 10),
          PixelButton(
            label: '发送',
            pixelIcon: PxIcon.bubble,
            fontSize: 9,
            color: McPalette.grass,
            onPressed: () => _sendComment(app, task),
          ),
        ],
      ),
    );
  }

  Future<void> _sendComment(AppModel app, TaskItem task) async {
    final text = _commentCtrl.text.trim();
    if (text.isEmpty) return;
    _commentCtrl.clear();
    await app.addComment('task', task.id, text);
  }
}
