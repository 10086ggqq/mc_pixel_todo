import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';

// ============ 计时系统：选择弹窗 + 全屏计时页 ============

String _fmt(int sec) {
  final h = sec ~/ 3600;
  final m = (sec % 3600) ~/ 60;
  final s = sec % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

/// 双击任务弹出的「你准备怎么记录这次任务？」弹窗
Future<void> showTimerPickDialog(BuildContext context, String taskId) async {
  final app = context.read<AppModel>();
  final task = app.taskById(taskId);
  if (task == null) return;
  if (app.timerActive) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('⚠ 已有一个专注正在进行中，请先结束它')),
    );
    return;
  }

  await showPixelDialog(
    context: context,
    title: '⛏ 开始专注',
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '你准备怎么记录这次任务？',
            style: bodyFont(size: 13, color: _subColor(context)),
          ),
          const SizedBox(height: 8),
          Text(
            task.title,
            style: bodyFont(size: 16, weight: FontWeight.bold),
          ),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.9,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              _TimeOption(label: '25', sub: '分钟', onTap: () => _start(context, taskId, 25)),
              _TimeOption(label: '45', sub: '分钟', onTap: () => _start(context, taskId, 45)),
              _TimeOption(label: '60', sub: '分钟', onTap: () => _start(context, taskId, 60)),
              _TimeOption(label: '90', sub: '分钟', onTap: () => _start(context, taskId, 90)),
              _TimeOption(label: '自定义', sub: '', onTap: () => _custom(context, taskId)),
              _TimeOption(label: '正计时', sub: '不限时', onTap: () => _startUp(context, taskId)),
            ],
          ),
        ],
      ),
    ),
  );
}

Color _subColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? McPalette.textSubDark
        : McPalette.textSub;

void _start(BuildContext context, String taskId, int minutes) {
  final app = context.read<AppModel>();
  final nav = Navigator.of(context);
  app.startCountdown(taskId, minutes);
  nav.pop(); // 关闭选择弹窗
  _pushTimerScreen(nav);
}

void _startUp(BuildContext context, String taskId) {
  final app = context.read<AppModel>();
  final nav = Navigator.of(context);
  app.startCountup(taskId);
  nav.pop();
  _pushTimerScreen(nav);
}

void _pushTimerScreen(NavigatorState nav) {
  nav.push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black87,
      pageBuilder: (_, __, ___) => const TimerScreen(),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ),
  );
}

void _custom(BuildContext context, String taskId) {
  final nav = Navigator.of(context);
  nav.pop();
  final controller = TextEditingController(text: '30');
  showPixelDialog(
    context: nav.context,
    title: '自定义倒计时',
    width: 340,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: '专注分钟数（5 - 240）',
              counterText: '',
            ),
            maxLength: 3,
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PixelButton(
                label: '取消',
                color: McPalette.stone,
                fontSize: 10,
                onPressed: () => Navigator.of(nav.context).pop(),
              ),
              const SizedBox(width: 12),
              PixelButton(
                label: '开始',
                color: McPalette.grass,
                fontSize: 10,
                onPressed: () {
                  final m = int.tryParse(controller.text.trim()) ?? 0;
                  if (m < 1) return;
                  final app = nav.context.read<AppModel>();
                  app.startCountdown(taskId, m.clamp(1, 480));
                  final nav2 = Navigator.of(nav.context);
                  nav2.pop();
                  _pushTimerScreen(nav2);
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _TimeOption extends StatelessWidget {
  final String label;
  final String sub;
  final VoidCallback onTap;
  const _TimeOption({required this.label, required this.sub, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: McPalette.obsidian,
          border: Border(
            top: BorderSide(color: McPalette.accent.withOpacity(0.6), width: 2),
            left: BorderSide(color: McPalette.accent.withOpacity(0.6), width: 2),
            right: BorderSide(color: Colors.black45, width: 2),
            bottom: BorderSide(color: Colors.black45, width: 2),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(label,
                style: pixelFont(size: 13, color: McPalette.xpGreen)),
            if (sub.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(sub,
                    style: bodyFont(size: 11, color: Colors.white54)),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------- 全屏计时页 ----------

Future<void> showTimerScreen(BuildContext context) {
  return Navigator.of(context).push(
    PageRouteBuilder(
      opaque: false,
      barrierColor: Colors.black87,
      pageBuilder: (_, __, ___) => const TimerScreen(),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
    ),
  );
}

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key});

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  final _commentCtrl = TextEditingController();
  bool _closing = false; // 防止重复 pop（自动关闭与手动完成只关一次，多关会把主页面弹掉导致黑屏）

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();

    // 计时结束后自动关闭并弹出 XP 提示（只执行一次）
    if (!app.timerActive && !_closing) {
      _closing = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pop();
        if (app.timerJustFinished) {
          app.clearJustFinished();
          _showXpToast(context, app.lastXpToast);
        }
      });
    }

    final task = app.timerTask;
    final isCountdown = app.timerType == TimerType.countdown;
    final remaining = app.timerRemainingSec;
    final total = app.timerPlannedSec;
    final progress = total > 0 ? (app.timerElapsedNow / total).clamp(0.0, 1.0) : 0.0;
    final paused = app.timerPhase == TimerPhase.paused;

    return Scaffold(
      backgroundColor: McPalette.obsidian,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PixelIcon(icon: PxIcon.pickaxe, size: 40, color: McPalette.gold),
                  const SizedBox(height: 16),
                  Text('正在专注',
                      style: pixelFont(size: 12, color: Colors.white54)),
                  const SizedBox(height: 12),
                  Text(
                    task?.title ?? '未知任务',
                    textAlign: TextAlign.center,
                    style: bodyFont(
                        size: 20, color: Colors.white, weight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  if (task != null)
                    Text(
                      '${app.folderNameOf(task)} · ${kQuadrantNames[task.quadrant]}',
                      style: bodyFont(size: 12, color: Colors.white38),
                    ),
                  const SizedBox(height: 28),
                  // 计时数字
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 230,
                        height: 230,
                        child: CustomPaint(
                          painter: _PixelRingPainter(
                            progress: progress,
                            color: isCountdown ? McPalette.xpGreen : McPalette.gold,
                          ),
                        ),
                      ),
                      Column(
                        children: [
                          Text(
                            _fmt(remaining),
                            style: pixelFont(
                                size: 34,
                                color: paused ? Colors.white38 : McPalette.xpGreen),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isCountdown
                                ? (paused ? '已暂停' : '倒计时中')
                                : (paused ? '已暂停' : '正计时中'),
                            style: bodyFont(size: 12, color: Colors.white54),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  // 控制按钮
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      PixelButton(
                        label: paused ? '继续' : '暂停',
                        pixelIcon: PxIcon.clock,
                        fontSize: 10,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        color: paused ? McPalette.grass : McPalette.gold,
                        onPressed: () {
                          if (paused) {
                            app.resumeTimer();
                          } else {
                            app.pauseTimer();
                          }
                        },
                      ),
                      const SizedBox(width: 16),
                      PixelButton(
                        label: '放弃',
                        fontSize: 10,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        color: McPalette.stoneDark,
                        onPressed: () => _confirm(context, app, false),
                      ),
                      const SizedBox(width: 16),
                      PixelButton(
                        label: '完成',
                        fontSize: 10,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 20, vertical: 12),
                        color: McPalette.grass,
                        onPressed: () => _confirm(context, app, true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  // 备注
                  SizedBox(
                    width: 340,
                    child: TextField(
                      controller: _commentCtrl,
                      maxLines: 2,
                      style: bodyFont(size: 13, color: Colors.white),
                      decoration: InputDecoration(
                        hintText: '写下此刻的想法（可选，会保存到专注记录）',
                        hintStyle: bodyFont(size: 12, color: Colors.white30),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _confirm(BuildContext context, AppModel app, bool completed) {
    if (_closing) return;
    _closing = true; // 立即置位，阻止 finishTimer 触发的重建再次自动 pop
    final comment = _commentCtrl.text.trim();
    app.finishTimer(completed: completed, comment: comment).then((_) {
      if (!mounted) return;
      Navigator.of(context).pop();
      _showXpToast(context, completed ? app.lastXpToast : '已结束本次专注');
    });
  }

  void _showXpToast(BuildContext context, String text) {
    if (text.isEmpty) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        backgroundColor: McPalette.obsidian,
        content: Row(
          children: [
            PixelIcon(icon: PxIcon.star, size: 14, color: McPalette.xpGreen),
            const SizedBox(width: 10),
            Text(text,
                style: pixelFont(size: 11, color: McPalette.xpGreen)),
          ],
        ),
      ),
    );
  }
}

/// 像素风圆环进度
class _PixelRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  _PixelRingPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final segs = 32;
    final radius = size.width / 2 - 10;
    final center = Offset(size.width / 2, size.height / 2);
    final gap = 0.09; // 弧度间隙，形成分块感

    for (var i = 0; i < segs; i++) {
      final start = -1.5708 + i * 2 * 3.14159 / segs + gap / 2;
      final sweep = 2 * 3.14159 / segs - gap;
      final on = (i / segs) < progress;
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..color = on ? color : Colors.white.withOpacity(0.08);
      canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start,
          sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _PixelRingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
