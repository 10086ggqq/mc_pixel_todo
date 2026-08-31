import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';
import '../timer/timer_dialog.dart';

// ============ 顶部 / 侧栏正在专注条 ============

String _fmt(int sec) {
  final h = sec ~/ 3600;
  final m = (sec % 3600) ~/ 60;
  final s = sec % 60;
  if (h > 0) {
    return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

/// 顶部横条：计时进行中时显示
class ActiveTimerBar extends StatelessWidget {
  const ActiveTimerBar({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    if (!app.timerActive) return const SizedBox.shrink();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: McPalette.obsidian,
        border: const Border(
          bottom: BorderSide(color: Colors.black45, width: 2),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            PixelIcon(icon: PxIcon.clock, size: 16, color: McPalette.xpGreen),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '⛏ 正在专注：${app.timerTask?.title ?? ''}',
                overflow: TextOverflow.ellipsis,
                style: bodyFont(size: 13, color: Colors.white),
              ),
            ),
            Text(
              _fmt(app.timerRemainingSec),
              style: pixelFont(size: 13, color: McPalette.xpGreen),
            ),
            const SizedBox(width: 12),
            PixelButton(
              label: '查看',
              fontSize: 8,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              color: McPalette.grass,
              onPressed: () => showTimerScreen(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// 侧栏专注卡片（桌面右侧面板用）
class ActiveTimerCard extends StatelessWidget {
  final bool compact;
  const ActiveTimerCard({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    return PixelCard(
      color: McPalette.obsidian,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            app.timerTask?.title ?? '',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: bodyFont(size: 13, color: Colors.white, weight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            _fmt(app.timerRemainingSec),
            style: pixelFont(size: 22, color: McPalette.xpGreen),
          ),
          const SizedBox(height: 4),
          Text(
            app.timerPhase == TimerPhase.paused ? '已暂停' : '专注中…',
            style: bodyFont(size: 11, color: Colors.white54),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  label: app.timerPhase == TimerPhase.paused ? '继续' : '暂停',
                  fontSize: 8,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  color: app.timerPhase == TimerPhase.paused
                      ? McPalette.grass
                      : McPalette.gold,
                  onPressed: () {
                    if (app.timerPhase == TimerPhase.paused) {
                      app.resumeTimer();
                    } else {
                      app.pauseTimer();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: PixelButton(
                  label: '结束',
                  fontSize: 8,
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  color: McPalette.danger,
                  onPressed: () => showTimerScreen(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
