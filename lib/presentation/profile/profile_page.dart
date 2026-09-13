import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/io_service.dart';
import '../../state/app_state.dart';
import '../../sync/sync_status.dart';
import 'cloud_sync_page.dart';
import 'import_export_page.dart';
import 'settings_page.dart';

// ============ 我的：个人数据中心 + 设置 + 数据管理 ============

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final doneCount = app.tasks.where((t) => t.isDone).length;
    final focusSec = app.sessions.fold<int>(0, (s, e) => s + e.durationSec);

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final statCols =
                (constraints.maxWidth ~/ 190).clamp(2, 5).toInt();
            final achCols =
                (constraints.maxWidth ~/ 210).clamp(2, 4).toInt();
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _buildHeaderCard(context, app, isDark),
                const SizedBox(height: 16),
                const SectionTitle('个人数据'),
                GridView.count(
                  crossAxisCount: statCols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 2.1,
                  children: [
                    StatChip(label: '总任务数', value: '${app.tasks.length}'),
                    StatChip(
                      label: '已完成',
                      value: '$doneCount',
                      valueColor: McPalette.grass,
                    ),
                    StatChip(
                      label: '未完成',
                      value: '${app.tasks.length - doneCount}',
                      valueColor:
                          isDark ? McPalette.lavaOrange : McPalette.accent,
                    ),
                    StatChip(label: '总专注时长', value: _fmtFocus(focusSec)),
                    StatChip(label: '复盘数', value: '${app.reviews.length}'),
                  ],
                ),
                const SizedBox(height: 16),
                const SectionTitle('成就'),
                GridView.count(
                  crossAxisCount: achCols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.15,
                  children: [
                    for (final def in kAchievements)
                      _buildAchievementCard(app, def, isDark),
                  ],
                ),
                const SizedBox(height: 16),
                const SectionTitle('数据管理'),
                _buildDataManage(context, isDark),
                const SizedBox(height: 16),
                const SectionTitle('外观'),
                _buildThemeSection(context, app, isDark),
                const SizedBox(height: 16),
                _buildCloudSyncEntry(context, app, isDark),
                const SizedBox(height: 16),
                _buildSettingsEntry(context, isDark),
                const SizedBox(height: 24),
                const SectionTitle('危险区'),
                _buildDangerZone(context),
                const SizedBox(height: 32),
              ],
            );
          },
        ),
      ),
    );
  }

  // ---------- 顶部个人卡 ----------

  Widget _buildHeaderCard(BuildContext context, AppModel app, bool isDark) {
    return PixelCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: isDark ? McPalette.deepslate : McPalette.grass,
                  border: Border.all(
                    color: isDark
                        ? McPalette.deepslateLight
                        : McPalette.grassDark,
                    width: 3,
                  ),
                ),
                child: Center(
                  child: PixelIcon(
                    icon: PxIcon.pickaxe,
                    size: 42,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    GestureDetector(
                      onTap: () => _editUserName(context),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              app.settings.userName,
                              overflow: TextOverflow.ellipsis,
                              style: bodyFont(
                                size: 18,
                                weight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.edit, size: 15, color: _subColor(isDark)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        PixelIcon(
                          icon: PxIcon.star,
                          size: 13,
                          color: McPalette.xpGreen,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'LV.${app.level}',
                          style: pixelFont(
                            size: 11,
                            color: McPalette.xpGreen,
                          ),
                        ),
                        const Spacer(),
                        PixelIcon(
                          icon: PxIcon.flame,
                          size: 13,
                          color: McPalette.lavaOrange,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '连续使用 ${app.settings.streakDays} 天',
                          style: bodyFont(
                            size: 12,
                            color: _subColor(isDark),
                            weight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          XpBar(
            value: app.levelProgress.$1,
            max: app.levelProgress.$2,
          ),
        ],
      ),
    );
  }

  Future<void> _editUserName(BuildContext context) async {
    final app = context.read<AppModel>();
    final name = await showPixelDialog<String>(
      context: context,
      title: '修改昵称',
      child: _NameDialog(initialName: app.settings.userName),
    );
    if (name == null || name.isEmpty) return;
    await app.updateSettings((s) => s.userName = name);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('✅ 昵称已更新')),
      );
    }
  }

  // ---------- 成就 ----------

  Widget _buildAchievementCard(
    AppModel app,
    AchievementDef def,
    bool isDark,
  ) {
    DateTime? unlockedAt;
    for (final r in app.db.achievements) {
      if (r.id == def.id) {
        unlockedAt = r.unlockedAt;
        break;
      }
    }
    final unlocked = unlockedAt != null;
    final icon = _kAchievementIcons[def.id] ?? PxIcon.trophy;
    final iconColor = unlocked
        ? McPalette.gold
        : (isDark ? McPalette.deepslateLight : McPalette.stone);
    final dateText = unlockedAt != null
        ? '${DateFormat('yyyy-MM-dd').format(unlockedAt)} 解锁'
        : '未解锁';

    return Opacity(
      opacity: unlocked ? 1 : 0.45,
      child: PixelCard(
        padding: const EdgeInsets.all(10),
        borderColor: unlocked ? McPalette.gold : null,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PixelIcon(icon: icon, size: 28, color: iconColor),
            const SizedBox(height: 8),
            Text(
              def.name,
              textAlign: TextAlign.center,
              style: bodyFont(size: 12, weight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              unlocked ? def.desc : '???',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: bodyFont(size: 10, color: _subColor(isDark)),
            ),
            const SizedBox(height: 4),
            Text(
              dateText,
              style: pixelFont(
                size: 8,
                color: unlocked
                    ? McPalette.gold
                    : (isDark ? McPalette.textSubDark : McPalette.textSub),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- 数据管理 ----------

  Widget _buildDataManage(BuildContext context, bool isDark) {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        PixelButton(
          label: '导出数据',
          pixelIcon: PxIcon.export,
          fontSize: 10,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const ImportExportPage(initialTab: 0),
            ),
          ),
        ),
        PixelButton(
          label: '导入数据',
          pixelIcon: PxIcon.import,
          fontSize: 10,
          color: McPalette.accent,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const ImportExportPage(initialTab: 1),
            ),
          ),
        ),
        PixelButton(
          label: '数据备份',
          pixelIcon: PxIcon.chest,
          fontSize: 10,
          color: McPalette.dirt,
          onPressed: () => _backupData(context),
        ),
        PixelButton(
          label: '数据恢复',
          materialIcon: Icons.restore,
          fontSize: 10,
          color: isDark ? McPalette.deepslateLight : McPalette.stoneDark,
          onPressed: () => _restoreData(context),
        ),
      ],
    );
  }

  Future<void> _backupData(BuildContext context) async {
    final app = context.read<AppModel>();
    try {
      await IoService.saveFile(
        'mc-todo-backup.json',
        jsonEncode(app.exportJson()),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ 备份已导出为 mc-todo-backup.json')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠ 备份失败，请重试')),
        );
      }
    }
  }

  Future<void> _restoreData(BuildContext context) async {
    final app = context.read<AppModel>();
    String? content;
    try {
      content =
          await IoService.pickAndReadFile(allowedExtensions: const ['json']);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠ 选择文件失败，请重试')),
        );
      }
      return;
    }
    if (content == null) return;

    Map<String, int> preview;
    try {
      preview = app.previewImport(content);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠ 这个宝箱打不开，文件格式似乎有问题')),
        );
      }
      return;
    }

    if (!context.mounted) return;
    final mode = await showPixelDialog<String>(
      context: context,
      title: '数据恢复预览',
      child: _RestorePreviewDialog(preview: preview),
    );
    if (mode == null) return;

    var overwrite = mode == 'overwrite';
    if (overwrite) {
      if (!context.mounted) return;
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

    try {
      await app.importJson(content, overwrite: overwrite);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ 导入完成')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠ 这个宝箱打不开，文件格式似乎有问题')),
        );
      }
    }
  }

  // ---------- 外观 / 设置入口 / 危险区 ----------

  Widget _buildThemeSection(BuildContext context, AppModel app, bool isDark) {
    final unselected = isDark ? McPalette.deepslateLight : McPalette.stone;
    final cur = app.settings.themeMode;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        PixelButton(
          label: 'Minecraft 亮色',
          fontSize: 10,
          color: cur == 'light' ? McPalette.grass : unselected,
          onPressed: () => app.setThemeMode('light'),
        ),
        PixelButton(
          label: 'Minecraft 暗色',
          fontSize: 10,
          color: cur == 'dark' ? McPalette.obsidian : unselected,
          onPressed: () => app.setThemeMode('dark'),
        ),
        PixelButton(
          label: '跟随系统',
          fontSize: 10,
          color: cur == 'system' ? McPalette.accent : unselected,
          onPressed: () => app.setThemeMode('system'),
        ),
      ],
    );
  }

  Widget _buildCloudSyncEntry(BuildContext context, AppModel app, bool isDark) {
    final sync = app.sync;
    final statusColor = switch (sync.status) {
      SyncStatus.idle => _subColor(isDark),
      SyncStatus.syncing => McPalette.accent,
      SyncStatus.success => McPalette.grass,
      SyncStatus.failed => McPalette.danger,
      SyncStatus.conflict => McPalette.lavaOrange,
    };
    final subtitle = sync.isConfigured
        ? '${sync.status.label} · 点此管理云同步'
        : '配置阿里云 OSS / S3 或 WebDAV，实现多设备同步';
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const CloudSyncPage()),
      ),
      child: PixelCard(
        child: Row(
          children: [
            PixelIcon(icon: PxIcon.cloud, size: 20, color: statusColor),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('云同步',
                      style: bodyFont(size: 14, weight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: bodyFont(size: 11, color: statusColor)),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: _subColor(isDark)),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsEntry(BuildContext context, bool isDark) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const SettingsPage()),
      ),
      child: PixelCard(
        child: Row(
          children: [
            PixelIcon(icon: PxIcon.gear, size: 20, color: McPalette.lavaOrange),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('设置',
                      style:
                          bodyFont(size: 14, weight: FontWeight.bold)),
                  const SizedBox(height: 2),
                  Text(
                    '计时长度 · 任务颜色 · 象限映射 · 提醒',
                    style: bodyFont(size: 11, color: _subColor(isDark)),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: _subColor(isDark)),
          ],
        ),
      ),
    );
  }

  Widget _buildDangerZone(BuildContext context) {
    return PixelCard(
      borderColor: McPalette.danger,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              PixelIcon(icon: PxIcon.sword, size: 16, color: McPalette.danger),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '清空后将删除全部数据且无法恢复，请谨慎操作。',
                  style: bodyFont(size: 12, color: McPalette.danger),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          PixelButton(
            label: '清空全部数据',
            color: McPalette.danger,
            fontSize: 10,
            onPressed: () => _confirmClearAll(context),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClearAll(BuildContext context) async {
    final app = context.read<AppModel>();
    final ok = await showPixelDialog<bool>(
      context: context,
      title: '⚠ 危险操作',
      child: const _ConfirmDialog(
        message: '将删除全部任务、文件夹、专注记录、复盘与成就，此操作无法撤销！',
        confirmLabel: '确认清空',
      ),
    );
    if (ok != true) return;
    try {
      await app.clearAllData();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('✅ 已清空全部数据')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('⚠ 操作失败，请重试')),
        );
      }
    }
  }
}

// ---------- 辅助 ----------

Color _subColor(bool isDark) =>
    isDark ? McPalette.textSubDark : McPalette.textSub;

String _fmtFocus(int sec) {
  final h = sec ~/ 3600;
  final m = (sec % 3600) ~/ 60;
  if (h > 0) return '$h小时$m分钟';
  if (m > 0) return '$m分钟';
  return '$sec秒';
}

const Map<String, int> _kAchievementIcons = {
  'first_task': PxIcon.pickaxe,
  'focus_10h': PxIcon.clock,
  'task_100': PxIcon.diamond,
  'streak_7': PxIcon.flame,
  'full_month': PxIcon.book,
  'level_10': PxIcon.star,
  'combo_5': PxIcon.sword,
  'focus_50h': PxIcon.trophy,
};

// ---------- 修改昵称对话框 ----------

class _NameDialog extends StatefulWidget {
  final String initialName;
  const _NameDialog({required this.initialName});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '给自己起个响亮的名号吧',
            style: bodyFont(size: 12, color: _subColor(isDark)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            autofocus: true,
            maxLength: 12,
            decoration: const InputDecoration(
              hintText: '输入新昵称',
              counterText: '',
            ),
            onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PixelButton(
                label: '取消',
                fontSize: 9,
                color: isDark ? McPalette.deepslateLight : McPalette.stone,
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 10),
              PixelButton(
                label: '确定',
                fontSize: 9,
                onPressed: () =>
                    Navigator.of(context).pop(_controller.text.trim()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------- 数据恢复预览对话框 ----------

class _RestorePreviewDialog extends StatelessWidget {
  final Map<String, int> preview;
  const _RestorePreviewDialog({required this.preview});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget row(String label, String unit) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              Text(label, style: bodyFont(size: 13)),
              const Spacer(),
              Text(
                '${preview[label] ?? 0} $unit',
                style: pixelFont(size: 10, color: McPalette.lavaOrange),
              ),
            ],
          ),
        );
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '发现以下内容：',
            style: bodyFont(size: 12, color: _subColor(isDark)),
          ),
          row('任务', '个'),
          row('文件夹', '个'),
          row('专注记录', '条'),
          row('复盘', '条'),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              PixelButton(
                label: '取消',
                fontSize: 9,
                color: isDark ? McPalette.deepslateLight : McPalette.stone,
                onPressed: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 10),
              PixelButton(
                label: '合并导入',
                fontSize: 9,
                onPressed: () => Navigator.of(context).pop('merge'),
              ),
              const SizedBox(width: 10),
              PixelButton(
                label: '覆盖导入',
                fontSize: 9,
                color: McPalette.danger,
                onPressed: () => Navigator.of(context).pop('overwrite'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------- 通用确认对话框 ----------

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
