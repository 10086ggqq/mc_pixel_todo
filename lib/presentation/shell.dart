import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/palette.dart';
import '../core/pixel_widgets.dart';
import '../core/theme.dart';
import '../state/app_state.dart';
import 'todo/todo_page.dart';
import 'quadrant/quadrant_page.dart';
import 'stats/stats_page.dart';
import 'profile/profile_page.dart';
import 'widgets/active_timer_bar.dart';

// ============ 响应式导航框架 ============
// 手机：底部导航 + 单栏
// 桌面：左侧 Sidebar + 中间内容 + 右侧今日数据面板

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  static const _pages = [
    TodoPage(),
    QuadrantPage(),
    StatsPage(),
    ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;
    final body = IndexedStack(index: _index, children: _pages);

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(
              index: _index,
              onChanged: (i) => setState(() => _index = i),
            ),
            const VerticalDivider(width: 2, thickness: 2, color: Colors.black26),
            Expanded(
              child: Column(
                children: [
                  const ActiveTimerBar(),
                  Expanded(child: body),
                ],
              ),
            ),
            const VerticalDivider(width: 2, thickness: 2, color: Colors.black26),
            const SizedBox(width: 280, child: TodayPanel()),
          ],
        ),
      );
    }

    return Scaffold(
      body: Column(
        children: [
          const ActiveTimerBar(),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: _BottomNav(
        index: _index,
        onChanged: (i) => setState(() => _index = i),
      ),
    );
  }
}

// ---------- 桌面侧边栏 ----------

class _Sidebar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  const _Sidebar({required this.index, required this.onChanged});

  static const _items = [
    (PxIcon.sword, '待办'),
    (PxIcon.diamond, '四象限'),
    (PxIcon.book, '可视化'),
    (PxIcon.gear, '我的'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final app = context.watch<AppModel>();
    return Container(
      width: 200,
      color: isDark ? McPalette.deepslate : McPalette.dirt,
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 24),
            // Logo
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  color: McPalette.grass,
                ),
                const SizedBox(width: 8),
                Text('MC TODO',
                    style: pixelFont(size: 13, color: Colors.white)),
              ],
            ),
            const SizedBox(height: 20),
            // XP 等级
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      PixelIcon(icon: PxIcon.star, size: 12, color: McPalette.xpGreen),
                      const SizedBox(width: 6),
                      Text('LV.${app.level}',
                          style: pixelFont(size: 11, color: McPalette.xpGreen)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  XpBar(
                    value: app.levelProgress.$1,
                    max: app.levelProgress.$2,
                    height: 10,
                    showText: false,
                  ),
                  const SizedBox(height: 4),
                  Text('${app.totalXp} XP',
                      style: pixelFont(size: 8, color: McPalette.xpGreen)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            ...List.generate(_items.length, (i) {
              final sel = i == index;
              return _NavItem(
                icon: _items[i].$1,
                label: _items[i].$2,
                selected: sel,
                onTap: () => onChanged(i),
              );
            }),
            const Spacer(),
            // 连续天数
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  PixelIcon(icon: PxIcon.flame, size: 14, color: McPalette.lavaOrange),
                  const SizedBox(width: 8),
                  Text('连续 ${app.settings.streakDays} 天',
                      style: bodyFont(size: 12, color: Colors.white70)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final int icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Colors.white24 : Colors.transparent,
          border: selected
              ? const Border(
                  top: BorderSide(color: Colors.white38, width: 2),
                  left: BorderSide(color: Colors.white38, width: 2),
                )
              : null,
        ),
        child: Row(
          children: [
            PixelIcon(
              icon: icon,
              size: 18,
              color: selected ? Colors.white : Colors.white54,
            ),
            const SizedBox(width: 12),
            Text(
              label,
              style: bodyFont(
                size: 14,
                color: selected ? Colors.white : Colors.white54,
                weight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------- 移动端底部导航 ----------

class _BottomNav extends StatelessWidget {
  final int index;
  final ValueChanged<int> onChanged;
  const _BottomNav({required this.index, required this.onChanged});

  static const _items = [
    (PxIcon.sword, '待办'),
    (PxIcon.diamond, '四象限'),
    (PxIcon.book, '可视化'),
    (PxIcon.gear, '我的'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: isDark ? McPalette.deepslate : McPalette.dirt,
        border: const Border(
          top: BorderSide(color: Colors.black45, width: 3),
        ),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(
            children: List.generate(_items.length, (i) {
              final sel = i == index;
              return Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onChanged(i),
                  child: Container(
                    margin: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: sel ? Colors.white24 : Colors.transparent,
                      border: sel
                          ? const Border(
                              top: BorderSide(color: Colors.white38, width: 2),
                              left: BorderSide(color: Colors.white38, width: 2),
                            )
                          : null,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        PixelIcon(
                          icon: _items[i].$1,
                          size: 20,
                          color: sel ? Colors.white : Colors.white54,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _items[i].$2,
                          style: bodyFont(
                            size: 11,
                            color: sel ? Colors.white : Colors.white54,
                            weight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}

// ---------- 桌面右侧今日数据面板 ----------

class TodayPanel extends StatelessWidget {
  const TodayPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final now = DateTime.now();
    final today = app.statsForRange(now, now);

    return Container(
      color: isDark ? McPalette.bgDark : McPalette.bg,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionTitle('今日数据'),
          PixelCard(
            child: Column(
              children: [
                _statRow('完成任务', '${today.tasksCompleted} 个', PxIcon.sword),
                const PixelDivider(),
                _statRow('专注时长', today.focusText, PxIcon.clock),
                const PixelDivider(),
                _statRow('获得经验', '${today.xpEarned} XP', PxIcon.star),
                const PixelDivider(),
                _statRow('连续专注', '${today.streakDays} 天', PxIcon.flame),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionTitle('正在专注'),
          app.timerActive
              ? ActiveTimerCard(compact: true)
              : PixelCard(
                  child: Text(
                    '双击任意任务开始专注',
                    style: bodyFont(
                        size: 12,
                        color: isDark
                            ? McPalette.textSubDark
                            : McPalette.textSub),
                  ),
                ),
          const SizedBox(height: 16),
          SectionTitle('快速操作'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PixelButton(
                label: '新任务',
                pixelIcon: PxIcon.sword,
                fontSize: 9,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                onPressed: () => Navigator.of(context).pushNamed('/task/new'),
              ),
              PixelButton(
                label: '写复盘',
                pixelIcon: PxIcon.bubble,
                fontSize: 9,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                color: McPalette.dirt,
                onPressed: () {},
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statRow(String label, String value, int icon) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          PixelIcon(icon: icon, size: 14, color: McPalette.lavaOrange),
          const SizedBox(width: 10),
          Text(label, style: bodyFont(size: 13)),
          const Spacer(),
          Text(value, style: pixelFont(size: 10)),
        ],
      ),
    );
  }
}
