import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../state/app_state.dart';

// ============ 复盘编辑页 ============
// daily / weekly / monthly 三种复盘：统计快照 + 文本编辑 + 保存

class ReviewEditorPage extends StatefulWidget {
  final String type; // 'daily' | 'weekly' | 'monthly'
  final String dateKey; // 2026-08-27 | 2026-W35 | 2026-08

  const ReviewEditorPage({
    super.key,
    required this.type,
    required this.dateKey,
  });

  @override
  State<ReviewEditorPage> createState() => _ReviewEditorPageState();
}

class _ReviewEditorPageState extends State<ReviewEditorPage> {
  late final AppModel _app;
  late final TextEditingController _controller;
  late final (DateTime, DateTime) _range;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppModel>();
    _controller = TextEditingController(
      text: _app.reviewOf(widget.type, widget.dateKey)?.text ?? '',
    );
    _range = _resolveRange();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 按 type + dateKey 解析出统计范围（start 含当天、end 含当天）
  (DateTime, DateTime) _resolveRange() {
    final now = DateTime.now();
    switch (widget.type) {
      case 'daily':
        final d = DateTime.tryParse(widget.dateKey) ?? now;
        final day = DateTime(d.year, d.month, d.day);
        return (day, day);
      case 'weekly':
        // 遍历该年找到 weeklyKey 一致的某一天，保证与 AppModel 周编号语义一致
        final m = RegExp(r'^(\d{4})-W(\d{1,2})$').firstMatch(widget.dateKey);
        if (m != null) {
          final year = int.parse(m.group(1)!);
          for (var d = DateTime(year, 1, 1);
              d.year == year;
              d = d.add(const Duration(days: 1))) {
            if (_app.weeklyKey(d) == widget.dateKey) {
              final s = _app.weekStart(d);
              return (s, s.add(const Duration(days: 6)));
            }
          }
        }
        final s = _app.weekStart(DateTime(now.year, now.month, now.day));
        return (s, s.add(const Duration(days: 6)));
      default: // monthly
        final d = DateTime.tryParse('${widget.dateKey}-01') ?? now;
        final lastDay = DateTime(d.year, d.month + 1, 0);
        return (DateTime(d.year, d.month, 1),
            DateTime(d.year, d.month, lastDay.day));
    }
  }

  String get _title => switch (widget.type) {
        'daily' => '今日复盘',
        'weekly' => '本周复盘',
        _ => '月度复盘',
      };

  String get _hint => switch (widget.type) {
        'daily' => '今天最大的收获是什么？',
        'weekly' => '这周效率怎么样？',
        _ => '这个月过得怎么样？',
      };

  String _secText(int sec) {
    final h = sec ~/ 3600;
    final m = (sec % 3600) ~/ 60;
    final s = sec % 60;
    if (h > 0) return '$h小时$m分';
    if (m > 0) return '$m分$s秒';
    return '$s秒';
  }

  // ---------------- 页面 ----------------

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final snapshot = _app.statsForRange(_range.$1, _range.$2);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '$_title · ${widget.dateKey}',
          style: pixelFont(size: 11, color: Colors.white),
        ),
        backgroundColor: isDark ? McPalette.deepslate : McPalette.dirt,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SectionTitle('统计快照'),
          PixelCard(
            child: Row(
              children: [
                Expanded(child: _snapshotCol('专注时长', snapshot.focusText, isDark)),
                _vDivider(isDark),
                Expanded(
                    child: _snapshotCol(
                        '完成任务', '${snapshot.tasksCompleted} 个', isDark)),
                _vDivider(isDark),
                Expanded(
                    child: _snapshotCol(
                        '最长专注', _secText(snapshot.maxFocusSec), isDark)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionTitle('复盘内容'),
          TextField(
            controller: _controller,
            maxLines: 10,
            minLines: 8,
            style: bodyFont(size: 14),
            decoration: InputDecoration(
              hintText: _hint,
              hintStyle: bodyFont(size: 13, color: sub),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: PixelButton(
              label: '保存复盘',
              pixelIcon: PxIcon.bubble,
              fontSize: 10,
              padding:
                  const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              color: isDark ? McPalette.lavaOrange : McPalette.grass,
              onPressed: _save,
            ),
          ),
        ],
      ),
    );
  }

  Widget _vDivider(bool isDark) {
    return Container(
      width: 2,
      height: 40,
      margin: const EdgeInsets.symmetric(horizontal: 8),
      color: isDark ? McPalette.deepslateLight : McPalette.stone,
    );
  }

  Widget _snapshotCol(String label, String value, bool isDark) {
    return Column(
      children: [
        Text(
          label,
          style: bodyFont(
            size: 11,
            color: isDark ? McPalette.textSubDark : McPalette.textSub,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          textAlign: TextAlign.center,
          style: pixelFont(
            size: 10,
            color: isDark ? McPalette.lavaOrange : McPalette.accent,
          ),
        ),
      ],
    );
  }

  // ---------------- 保存 ----------------

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final s = _app.statsForRange(_range.$1, _range.$2);
    await _app.saveReview(widget.type, widget.dateKey, _controller.text.trim(), {
      'focusSec': s.focusSec,
      'tasksCompleted': s.tasksCompleted,
      'maxFocusSec': s.maxFocusSec,
    });
    messenger.showSnackBar(const SnackBar(content: Text('复盘已保存')));
    nav.pop();
  }
}
