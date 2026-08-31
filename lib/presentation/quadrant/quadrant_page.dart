import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../widgets/task_tile.dart';

// ============ 四象限页：任务颜色决定象限，拖拽任务可切换象限 ============
// 左上 I 重要且紧急 / 右上 II 重要不紧急
// 左下 III 不重要但紧急 / 右下 IV 不重要不紧急

class QuadrantPage extends StatelessWidget {
  const QuadrantPage({super.key});

  static const List<String> _roman = ['', 'I', 'II', 'III', 'IV'];

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isWide = MediaQuery.of(context).size.width >= 700;

    final header = _buildHeader(context, app);
    final grid = _buildGrid(context, app);

    if (isWide) {
      return Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              const SizedBox(height: 10),
              Expanded(child: grid),
            ],
          ),
        ),
      );
    }

    // 窄屏：象限纵向排列，每个象限占满整行宽度，任务更易读
    // （2x2 时每象限仅约半屏宽，任务卡片过窄难以看清）
    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 10),
            _buildNarrowGrid(context, app),
          ],
        ),
      ),
    );
  }

  // ---------- 窄屏：象限纵向堆叠（全宽卡片，可拖拽换象限） ----------

  Widget _buildNarrowGrid(BuildContext context, AppModel app) {
    return Column(
      children: [
        for (var q = 1; q <= 4; q++)
          Padding(
            padding: EdgeInsets.only(bottom: q < 4 ? 12 : 0),
            child: SizedBox(
              height: 320, // 父卡片含「当前子任务」行，加高避免拥挤
              width: double.infinity,
              child: _buildQuadrant(context, app, q),
            ),
          ),
      ],
    );
  }

  // ---------- 顶部标题 + 颜色映射按钮 ----------

  Widget _buildHeader(BuildContext context, AppModel app) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      children: [
        PixelIcon(
          icon: PxIcon.diamond,
          size: 30,
          color: isDark ? McPalette.lavaOrange : McPalette.accent,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('四象限', style: pixelFont(size: 15)),
              const SizedBox(height: 4),
              Text(
                '颜色即象限 · 拖拽任务可切换象限 · 双击任务开始专注',
                style: bodyFont(
                  size: 11,
                  color: isDark ? McPalette.textSubDark : McPalette.textSub,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------- 2x2 网格 + 十字坐标轴 ----------

  Widget _buildGrid(BuildContext context, AppModel app) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final axisColor = isDark ? McPalette.dirt : McPalette.dirtDark;

    return Stack(
      children: [
        // 四象限网格（四周留白给轴线标注）
        Padding(
          padding: const EdgeInsets.fromLTRB(42, 20, 42, 20),
          child: Column(
            children: [
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildQuadrant(context, app, 1)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildQuadrant(context, app, 2)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _buildQuadrant(context, app, 3)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildQuadrant(context, app, 4)),
                  ],
                ),
              ),
            ],
          ),
        ),
        // 纵轴（贯穿全高，中心交叉）
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(child: SizedBox()),
              Container(width: 5, color: axisColor),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
        // 横轴（贯穿全宽，中心交叉）
        Positioned.fill(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(child: SizedBox()),
              Container(height: 5, color: axisColor),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
        // 中心交叉点装饰方块
        Center(
          child: Container(
            width: 15,
            height: 15,
            decoration: BoxDecoration(
              color: axisColor,
              border: Border.all(color: Colors.black45, width: 2),
            ),
          ),
        ),
        // 轴线标注：纵轴上=重要 下=不重要，横轴左=紧急 右=不紧急
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Align(
            alignment: Alignment.topCenter,
            child: _axisLabel('重要', axisColor),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Align(
            alignment: Alignment.bottomCenter,
            child: _axisLabel('不重要', axisColor),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _axisLabel('紧急', axisColor),
          ),
        ),
        Positioned(
          right: 0,
          top: 0,
          bottom: 0,
          child: Align(
            alignment: Alignment.centerRight,
            child: _axisLabel('不紧急', axisColor),
          ),
        ),
      ],
    );
  }

  Widget _axisLabel(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: color,
        border: Border.all(color: Colors.black45, width: 2),
      ),
      child: Text(
        text,
        style: bodyFont(size: 9, color: Colors.white, weight: FontWeight.bold),
      ),
    );
  }

  // ---------- 单个象限（DragTarget，拖入改颜色） ----------

  Widget _buildQuadrant(BuildContext context, AppModel app, int q) {
    final tasks = app.tasksInQuadrant(q);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tint = _quadrantColor(q);

    return DragTarget<String>(
      onAccept: (taskId) => _moveTaskToQuadrant(app, taskId, q),
      builder: (context, candidate, rejected) {
        final dragging = candidate.isNotEmpty;
        return PixelCard(
          padding: const EdgeInsets.all(8),
          borderColor: dragging ? McPalette.gold : null,
          color: dragging ? McPalette.gold.withOpacity(0.12) : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(width: 10, height: 10, color: tint),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${_roman[q]} · ${kQuadrantNames[q]}',
                      style: pixelFont(size: 10),
                    ),
                  ),
                  Text(
                    '${tasks.length}',
                    style: pixelFont(
                      size: 9,
                      color: isDark ? McPalette.textSubDark : McPalette.textSub,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: tasks.isEmpty
                    ? _buildEmpty(context)
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        itemCount: tasks.length,
                        itemBuilder: (context, i) {
                          final task = tasks[i];
                          return Draggable<String>(
                            data: task.id,
                            feedback: _DragFeedback(task: task),
                            childWhenDragging: Opacity(
                              opacity: 0.35,
                              child: TaskTile(
                                task: task,
                                margin: const EdgeInsets.symmetric(
                                    horizontal: 2, vertical: 2),
                              ),
                            ),
                            child: TaskTile(
                              task: task,
                              margin: const EdgeInsets.symmetric(
                                  horizontal: 2, vertical: 2),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          PixelIcon(
            icon: PxIcon.chest,
            size: 26,
            color: isDark ? McPalette.deepslateLight : McPalette.stone,
          ),
          const SizedBox(height: 8),
          Text('这个象限还没有任务', style: bodyFont(size: 11, color: sub)),
          const SizedBox(height: 2),
          Text(
            '把任务拖进来试试',
            style: bodyFont(size: 10, color: sub.withOpacity(0.7)),
          ),
        ],
      ),
    );
  }

  /// 拖入象限：把任务颜色改为该象限对应的颜色
  void _moveTaskToQuadrant(AppModel app, String taskId, int q) {
    final task = app.taskById(taskId);
    if (task == null) return;
    if (task.quadrant == q) return;
    app.setTaskColor(taskId, q - 1);
  }

  /// 该象限的代表色（红/黄/蓝/绿 固定绑定）
  Color _quadrantColor(int q) => kTaskQuadrantColors[q - 1].color;

}

// ---------- 拖拽反馈卡片（跟随手指的轻量像素卡片） ----------

class _DragFeedback extends StatelessWidget {
  final TaskItem task;
  const _DragFeedback({required this.task});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = task.colorDef.color;
    return Material(
      type: MaterialType.transparency,
      child: Container(
        width: 230,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? McPalette.cardDark : McPalette.card,
          border: Border.all(color: McPalette.gold, width: 3),
        ),
        child: Row(
          children: [
            Container(width: 6, height: 30, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                task.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: bodyFont(size: 13, weight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
