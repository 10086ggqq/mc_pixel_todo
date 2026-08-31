import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/io_service.dart';
import '../../state/app_state.dart';
import 'pixel_charts.dart';
import 'review_editor.dart';
import 'word_cloud_page.dart';

// ============ 可视化：统计中心 ============
// 时间范围切换 / 概览与趋势图表 / 四象限分布 / 专注记录
// 我的复盘 / 月度词云 / 数据导出

enum _RangeType { today, yesterday, thisWeek, lastWeek, thisMonth, lastMonth, custom }

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  static const List<(_RangeType, String)> _ranges = [
    (_RangeType.today, '今天'),
    (_RangeType.yesterday, '昨天'),
    (_RangeType.thisWeek, '本周'),
    (_RangeType.lastWeek, '上周'),
    (_RangeType.thisMonth, '本月'),
    (_RangeType.lastMonth, '上月'),
    (_RangeType.custom, '自定义'),
  ];

  _RangeType _range = _RangeType.today;
  DateTime? _customStart;
  DateTime? _customEnd;
  late DateTime _cloudMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _cloudMonth = DateTime(now.year, now.month, 1);
    _customStart = DateTime(now.year, now.month, 1);
    _customEnd = DateTime(now.year, now.month, now.day);
  }

  // ---------------- 范围计算 ----------------

  DateTime _weekStart(DateTime d) => d.subtract(Duration(days: d.weekday - 1));

  /// 返回 (start, end)，两端均为「当天 0 点」，end 含当天
  (DateTime, DateTime) _rangeDates() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final thisWeekStart = _weekStart(today);
    switch (_range) {
      case _RangeType.today:
        return (today, today);
      case _RangeType.yesterday:
        final y = today.subtract(const Duration(days: 1));
        return (y, y);
      case _RangeType.thisWeek:
        return (thisWeekStart, today);
      case _RangeType.lastWeek:
        final s = thisWeekStart.subtract(const Duration(days: 7));
        return (s, s.add(const Duration(days: 6)));
      case _RangeType.thisMonth:
        return (DateTime(now.year, now.month, 1), today);
      case _RangeType.lastMonth:
        final s = DateTime(now.year, now.month - 1, 1);
        final e = DateTime(now.year, now.month, 0);
        return (s, e);
      case _RangeType.custom:
        return (_customStart ?? today, _customEnd ?? today);
    }
  }

  String _rangeText() {
    final (s, e) = _rangeDates();
    final df = DateFormat('yyyy-MM-dd');
    return s == e ? df.format(s) : '${df.format(s)} ~ ${df.format(e)}';
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
      initialDateRange: DateTimeRange(
        start: _customStart ?? DateTime(today.year, today.month, 1),
        end: _customEnd ?? today,
      ),
      helpText: '选择统计范围',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (picked != null) {
      setState(() {
        _range = _RangeType.custom;
        _customStart = DateTime(
            picked.start.year, picked.start.month, picked.start.day);
        _customEnd = DateTime(
            picked.end.year, picked.end.month, picked.end.day);
      });
    }
  }

  String _secText(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    if (h > 0) return '$h小时$m分';
    if (m > 0) return '$m分$s秒';
    return '$s秒';
  }

  // ---------------- 页面骨架 ----------------

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (start, end) = _rangeDates();
    final stats = app.statsForRange(start, end);
    final days = math.min(end.difference(start).inDays + 1, 30);

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _header(app, isDark),
            _rangeBar(isDark),
            const SizedBox(height: 16),
            SectionTitle('数据总览'),
            _overviewGrid(app, stats, start, end),
            const SizedBox(height: 16),
            SectionTitle('专注速览'),
            _focusCards(app, isDark),
            const SizedBox(height: 16),
            SectionTitle('专注趋势（$days 天 · 小时）'),
            PixelCard(
              child: PixelBarChart(
                data: [
                  for (final (d, sec) in app.dailyFocusSeries(start, days))
                    ('${d.day}', sec / 3600.0),
                ],
                height: 190,
                valueSuffix: 'h',
                maxLabels: 10,
                color: isDark ? McPalette.xpGreen : McPalette.grass,
              ),
            ),
            const SizedBox(height: 16),
            SectionTitle('任务完成趋势（$days 天）'),
            PixelCard(
              child: PixelLineChart(
                data: [
                  for (final (d, n) in app.dailyTaskSeries(start, days))
                    ('${d.day}', n.toDouble()),
                ],
                height: 170,
                maxLabels: 10,
                color: isDark ? McPalette.lavaOrange : McPalette.dirt,
              ),
            ),
            const SizedBox(height: 16),
            SectionTitle('四象限分布'),
            _quadrantSection(app.quadrantDistribution(start, end)),
            const SizedBox(height: 16),
            SectionTitle('近 12 周专注热力图'),
            PixelCard(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: PixelHeatMap(
                  data: _heatData(app),
                  weeks: 12,
                  cellSize: 13,
                ),
              ),
            ),
            const SizedBox(height: 16),
            SectionTitle('专注记录'),
            _sessionsSection(app, start, end, isDark),
            const SizedBox(height: 16),
            SectionTitle('我的复盘'),
            _reviewSection(app, isDark),
            const SizedBox(height: 16),
            SectionTitle('月度词云'),
            _cloudSection(app, isDark),
            const SizedBox(height: 16),
            SectionTitle('导出数据'),
            _exportSection(app, isDark),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // ---------------- 各区块 ----------------

  Widget _header(AppModel app, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          PixelIcon(
            icon: PxIcon.book,
            size: 26,
            color: isDark ? McPalette.lavaOrange : McPalette.grass,
          ),
          const SizedBox(width: 10),
          Text(
            '统计中心',
            style: pixelFont(
              size: 16,
              color: isDark ? McPalette.textDark : McPalette.text,
            ),
          ),
          const Spacer(),
          PixelIcon(icon: PxIcon.star, size: 12, color: McPalette.xpGreen),
          const SizedBox(width: 6),
          Text(
            'LV.${app.level} · ${app.totalXp} XP',
            style: pixelFont(size: 10, color: McPalette.xpGreen),
          ),
        ],
      ),
    );
  }

  Widget _rangeBar(bool isDark) {
    return PixelCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (type, label) in _ranges) ...[
                  PixelButton(
                    label: label,
                    fontSize: 9,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    color: _range == type
                        ? (isDark ? McPalette.lavaOrange : McPalette.grass)
                        : (isDark ? McPalette.deepslateLight : McPalette.stone),
                    onPressed: type == _RangeType.custom
                        ? _pickCustomRange
                        : () => setState(() => _range = type),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '当前范围：${_rangeText()}',
            style: bodyFont(
              size: 11,
              color: isDark ? McPalette.textSubDark : McPalette.textSub,
            ),
          ),
        ],
      ),
    );
  }

  Widget _overviewGrid(
      AppModel app, StatsSummary stats, DateTime start, DateTime end) {
    final endEx = end.add(const Duration(days: 1));
    // 近似未完成：范围内创建但尚未完成的任务数
    final open = app.tasks
        .where((t) =>
            !t.isDone &&
            !t.createdAt.isBefore(start) &&
            t.createdAt.isBefore(endEx))
        .length;
    final total = stats.tasksCompleted + open;
    final rate = total == 0 ? 0.0 : stats.tasksCompleted / total;

    final chips = <(String, String, Color?)>[
      ('完成任务', '${stats.tasksCompleted} 个', null),
      ('专注时长', stats.focusText, McPalette.xpGreen),
      ('完成率', '${(rate * 100).round()}%', null),
      ('连续专注', '${stats.streakDays} 天', null),
      ('获得经验', '${stats.xpEarned} XP', null),
    ];

    return LayoutBuilder(builder: (context, c) {
      final n = c.maxWidth >= 760 ? 5 : (c.maxWidth >= 470 ? 3 : 2);
      final w = (c.maxWidth - (n - 1) * 10) / n;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final (label, value, color) in chips)
            SizedBox(
              width: w,
              child: StatChip(
                  label: label, value: value, valueColor: color),
            ),
        ],
      );
    });
  }

  Widget _focusCards(AppModel app, bool isDark) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final items = <(String, StatsSummary)>[
      ('今日专注', app.statsForRange(today, today)),
      ('本周专注', app.statsForRange(app.weekStart(today), today)),
      ('本月专注', app.statsForRange(DateTime(now.year, now.month, 1), today)),
    ];
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;

    Widget card(String label, StatsSummary s) {
      return PixelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PixelIcon(
                    icon: PxIcon.clock,
                    size: 12,
                    color: isDark ? McPalette.lavaOrange : McPalette.dirt),
                const SizedBox(width: 6),
                Text(label, style: bodyFont(size: 11, color: sub)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              s.focusText,
              style: pixelFont(
                size: 12,
                color: isDark ? McPalette.lavaOrange : McPalette.accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${s.tasksCompleted} 个任务 · ${s.sessions} 次专注',
              style: bodyFont(size: 10, color: sub),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 560) {
        // IntrinsicHeight 提供有限高度，避免在无限高度的
        // ListView 中 stretch 导致 "infinite height" 异常
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: card(items[0].$1, items[0].$2)),
              const SizedBox(width: 10),
              Expanded(child: card(items[1].$1, items[1].$2)),
              const SizedBox(width: 10),
              Expanded(child: card(items[2].$1, items[2].$2)),
            ],
          ),
        );
      }
      return Column(
        children: [
          for (final (label, s) in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: card(label, s),
            ),
        ],
      );
    });
  }

  Widget _quadrantSection(Map<int, int> qd) {
    final total = qd.values.fold(0, (a, b) => a + b);
    final colors = <int, Color>{
      for (var q = 1; q <= 4; q++) q: kTaskQuadrantColors[q - 1].color,
    };
    return PixelCard(
      child: Column(
        children: [
          for (final q in const [1, 2, 3, 4])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 126,
                    child: Text(
                      kQuadrantShort[q],
                      style: bodyFont(size: 11),
                    ),
                  ),
                  SizedBox(
                    width: 36,
                    child: Text(
                      '${qd[q] ?? 0}',
                      style: pixelFont(size: 11),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PixelProgress(
                      ratio: total > 0 ? (qd[q] ?? 0) / total : 0,
                      color: colors[q],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<(DateTime, int)> _heatData(AppModel app) {
    final today = DateTime.now();
    final day0 = DateTime(today.year, today.month, today.day);
    final monday = day0.subtract(Duration(days: day0.weekday - 1));
    final start = monday.subtract(const Duration(days: 7 * 11));
    return app.dailyFocusSeries(start, 84);
  }

  Widget _sessionsSection(
      AppModel app, DateTime start, DateTime end, bool isDark) {
    final endEx = end.add(const Duration(days: 1));
    final list = app.sessions
        .where((s) =>
            !s.startAt.isBefore(start) && s.startAt.isBefore(endEx))
        .toList()
      ..sort((a, b) => b.startAt.compareTo(a.startAt));
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;

    if (list.isEmpty) {
      return PixelCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(
            '这段时间还没有专注记录，去挖一会儿矿吧 ⛏',
            style: bodyFont(size: 12, color: sub),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final s in list.take(20))
          PixelCard(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      color: s.completed ? McPalette.xpGreen : McPalette.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        s.taskTitle,
                        overflow: TextOverflow.ellipsis,
                        style: bodyFont(size: 13, weight: FontWeight.bold),
                      ),
                    ),
                    PixelTag(
                      s.type == TimerType.countdown ? '倒计时' : '正计时',
                      isDark ? McPalette.lavaOrange : McPalette.accent,
                    ),
                    const SizedBox(width: 6),
                    PixelTag(
                      s.completed ? '完成' : '中断',
                      s.completed ? McPalette.xpGreen : McPalette.danger,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '${DateFormat('MM-dd HH:mm').format(s.startAt)} ~ '
                  '${DateFormat('HH:mm').format(s.endAt)} · ${_secText(s.durationSec)}',
                  style: pixelFont(size: 8, color: sub),
                ),
                if (s.comment.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '💬 ${s.comment}',
                      style: bodyFont(size: 11, color: sub),
                    ),
                  ),
              ],
            ),
          ),
        if (list.length > 20)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: Text(
              '… 仅显示最近 20 条，共 ${list.length} 条记录',
              style: bodyFont(size: 10, color: sub),
            ),
          ),
      ],
    );
  }

  Widget _reviewSection(AppModel app, bool isDark) {
    final now = DateTime.now();
    final entries = <(String, String, String)>[
      ('今日复盘', 'daily', app.dailyKey(now)),
      ('本周复盘', 'weekly', app.weeklyKey(now)),
      ('本月复盘', 'monthly', app.monthlyKey(now)),
    ];
    return Column(
      children: [
        for (final (label, type, dateKey) in entries)
          _reviewCard(app, label, type, dateKey, isDark),
      ],
    );
  }

  Widget _reviewCard(
      AppModel app, String label, String type, String dateKey, bool isDark) {
    final r = app.reviewOf(type, dateKey);
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return PixelCard(
      margin: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openReview(type, dateKey),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PixelIcon(
                  icon: PxIcon.bubble,
                  size: 16,
                  color: isDark ? McPalette.lavaOrange : McPalette.dirt,
                ),
                const SizedBox(width: 10),
                Text(label, style: bodyFont(size: 13, weight: FontWeight.bold)),
                const Spacer(),
                if (r == null)
                  PixelButton(
                    label: '💬 写下复盘',
                    fontSize: 9,
                    usePixelFont: false,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    color: isDark ? McPalette.lavaOrange : McPalette.grass,
                    onPressed: () => _openReview(type, dateKey),
                  )
                else
                  Icon(Icons.chevron_right, size: 20, color: sub),
              ],
            ),
            if (r != null && r.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  r.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: bodyFont(size: 12, color: sub),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _openReview(String type, String dateKey) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReviewEditorPage(type: type, dateKey: dateKey),
    ));
  }

  // ---------------- 月度词云 ----------------

  Widget _cloudSection(AppModel app, bool isDark) {
    final now = DateTime.now();
    final months =
        List.generate(12, (i) => DateTime(now.year, now.month - i, 1));
    final text = isDark ? McPalette.textDark : McPalette.text;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;

    final words = app.wordFrequency(_cloudMonth);
    final complete = app.monthIsComplete(_cloudMonth);

    Widget body;
    if (!complete) {
      body = EmptyState(
        title: '这个月的世界还没有探索完',
        subtitle: '月度词云会在月份结束后生成，先去完成更多任务吧',
        pixelIcon: PxIcon.cloud,
      );
    } else if (words.isEmpty) {
      body = EmptyState(
        title: '这个月没有留下足迹',
        subtitle: '完成一些任务后，这里会长出关键词',
        pixelIcon: PxIcon.cloud,
      );
    } else {
      // 预览：前 30 词，字号随频次 10-26px
      final preview = words.take(30).toList();
      final maxF = preview.first.$2;
      final minF = preview.last.$2;
      final span = (maxF - minF).clamp(1, maxF);
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => WordCloudPage(month: _cloudMonth),
        )),
        child: PixelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < preview.length; i++)
                    Text(
                      preview[i].$1,
                      style: bodyFont(
                        size: (10 + 16 * (preview[i].$2 - minF) / span)
                            .clamp(10.0, 26.0)
                            .toDouble(),
                        weight: FontWeight.bold,
                        color: kTaskColors[i % kTaskColors.length].color,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '点击查看完整词云与导出 →',
                style: bodyFont(size: 10, color: sub),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('统计月份', style: bodyFont(size: 12, color: text)),
            const SizedBox(width: 12),
            PixelCard(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: DropdownButton<DateTime>(
                value: _cloudMonth,
                items: [
                  for (final m in months)
                    DropdownMenuItem(
                      value: m,
                      child: Text(DateFormat('yyyy年M月').format(m)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _cloudMonth = v);
                },
                underline: const SizedBox(),
                isDense: true,
                style: bodyFont(size: 12, color: text),
                dropdownColor:
                    isDark ? McPalette.cardDark : McPalette.card,
                icon: Icon(Icons.arrow_drop_down, color: sub),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        body,
      ],
    );
  }

  // ---------------- 导出 ----------------

  Widget _exportSection(AppModel app, bool isDark) {
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PixelButton(
              label: 'JSON',
              pixelIcon: PxIcon.export,
              fontSize: 9,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: McPalette.accent,
              onPressed: () => _export(app, 'json'),
            ),
            PixelButton(
              label: 'CSV',
              pixelIcon: PxIcon.export,
              fontSize: 9,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: isDark ? McPalette.xpGreen : McPalette.grass,
              onPressed: () => _export(app, 'csv'),
            ),
            PixelButton(
              label: 'TXT',
              pixelIcon: PxIcon.export,
              fontSize: 9,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: McPalette.stone,
              onPressed: () => _export(app, 'txt'),
            ),
            PixelButton(
              label: 'Markdown',
              pixelIcon: PxIcon.export,
              fontSize: 9,
              usePixelFont: false,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: McPalette.gold,
              onPressed: () => _export(app, 'md'),
            ),
            PixelButton(
              label: 'ZIP',
              pixelIcon: PxIcon.export,
              fontSize: 9,
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: kTaskColors[5].color,
              onPressed: () => _export(app, 'zip'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'ZIP 包含 JSON + CSV + README，导入时请选择其中的 JSON 文件',
          style: bodyFont(size: 10, color: sub),
        ),
      ],
    );
  }

  Future<void> _export(AppModel app, String kind) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      switch (kind) {
        case 'json':
          await IoService.saveFile(
              'mc-todo-backup.json', jsonEncode(app.exportJson()));
          break;
        case 'csv':
          await IoService.saveFile('mc-todo-backup.csv',
              IoService.tasksToCsv(app.tasks, app.folders));
          break;
        case 'txt':
          await IoService.saveFile(
              'mc-todo-backup.txt',
              IoService.tasksToTxt(
                  app.tasks, app.folders, app.sessions));
          break;
        case 'md':
          await IoService.saveFile('mc-todo-backup.md',
              IoService.tasksToMarkdown(app.exportJson()));
          break;
        case 'zip':
          await IoService.saveFile('mc-todo-backup.zip',
              IoService.buildZip(app.exportJson()));
          break;
      }
      messenger.showSnackBar(
          const SnackBar(content: Text('✅ 导出成功')));
    } catch (_) {
      messenger.showSnackBar(
          const SnackBar(content: Text('⚠ 这个宝箱打不开，请重试')));
    }
  }
}
