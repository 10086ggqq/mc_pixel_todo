import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';

// ============ 设置：计时长度 / 默认颜色 / 提醒 ============

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Future<void> _save(void Function(AppSettings s) fn) async {
    final app = context.read<AppModel>();
    await app.updateSettings(fn);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('设置已保存')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final s = app.settings;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final unselected = isDark ? McPalette.deepslateLight : McPalette.stone;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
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
                  Text('设置', style: pixelFont(size: 14)),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const SectionTitle('默认计时长度'),
                  PixelCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('新建专注时默认使用的倒计时长度',
                            style: bodyFont(size: 11, color: sub)),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final m in const [25, 45, 60, 90])
                              PixelButton(
                                label: '$m 分钟',
                                pixelIcon: PxIcon.clock,
                                fontSize: 10,
                                color: s.defaultTimerMinutes == m
                                    ? McPalette.grass
                                    : unselected,
                                onPressed: () =>
                                    _save((x) => x.defaultTimerMinutes = m),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const SectionTitle('默认任务颜色'),
                  PixelCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('新建任务时默认使用的颜色（颜色即象限）',
                            style: bodyFont(size: 11, color: sub)),
                        const SizedBox(height: 12),
                        QuadrantColorPicker(
                          selected: s.defaultColorIndex.clamp(0, 3),
                          onChanged: (i) =>
                              _save((x) => x.defaultColorIndex = i),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  const SectionTitle('提醒'),
                  PixelCard(
                    child: Row(
                      children: [
                        PixelIcon(
                          icon: PxIcon.bubble,
                          size: 16,
                          color: McPalette.lavaOrange,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('提醒通知',
                                  style: bodyFont(
                                      size: 14, weight: FontWeight.bold)),
                              const SizedBox(height: 2),
                              Text('开启后接收专注与任务提醒',
                                  style: bodyFont(size: 11, color: sub)),
                            ],
                          ),
                        ),
                        Switch(
                          value: s.notifications,
                          activeColor: McPalette.grass,
                          onChanged: (v) =>
                              _save((x) => x.notifications = v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

}
