import 'dart:math' as math;
import 'dart:ui' show ImageByteFormat;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../../core/palette.dart';
import '../../core/pixel_widgets.dart';
import '../../core/theme.dart';
import '../../models/models.dart';
import '../../services/io_service.dart';
import '../../state/app_state.dart';
import 'review_editor.dart';

// ============ 月度效率词云页 ============
// 词云展示 + PNG / TXT / Markdown / SVG 导出 + 本月复盘入口

class WordCloudPage extends StatefulWidget {
  final DateTime month; // 月首日期

  const WordCloudPage({super.key, required this.month});

  @override
  State<WordCloudPage> createState() => _WordCloudPageState();
}

/// 词云中的单个词（页面渲染与 SVG 导出共用同一套字号/字体规则）
class _CloudWord {
  final String word;
  final int freq;
  final double fontSize;
  final bool latin;
  final Color color;
  _CloudWord(this.word, this.freq, this.fontSize, this.latin, this.color);
}

class _WordCloudPageState extends State<WordCloudPage> {
  final GlobalKey _boundaryKey = GlobalKey();

  bool _isLatin(String w) =>
      RegExp(r'^[A-Za-z0-9#+./-]+$').hasMatch(w);

  /// 字号：10 + 频次 * 2，上限 28（拉丁像素字视觉更宽，缩到 0.8）
  double _fontSizeFor(int freq, bool latin) {
    final fs = (10 + freq * 2.0).clamp(10.0, 28.0).toDouble();
    return latin ? fs * 0.8 : fs;
  }

  List<_CloudWord> _cloudWords(List<(String, int)> words) {
    return [
      for (var i = 0; i < words.length; i++)
        _CloudWord(
          words[i].$1,
          words[i].$2,
          _fontSizeFor(words[i].$2, _isLatin(words[i].$1)),
          _isLatin(words[i].$1),
          kTaskColors[i % kTaskColors.length].color,
        ),
    ];
  }

  String get _monthLabel => DateFormat('yyyy年M月').format(widget.month);

  String get _fileBase => 'wordcloud-${DateFormat('yyyy-MM').format(widget.month)}';

  // ---------------- 页面 ----------------

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppModel>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;

    final monthStart = DateTime(widget.month.year, widget.month.month, 1);
    final monthEnd = DateTime(widget.month.year, widget.month.month + 1, 0);
    final words = app.wordFrequency(widget.month);
    final stats = app.statsForRange(monthStart, monthEnd);
    final completed = app.completedCountInMonth(widget.month);
    final top5 = words.take(5).map((e) => e.$1).join(' · ');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '$_monthLabel效率词云',
          style: pixelFont(size: 11, color: Colors.white),
        ),
        backgroundColor: isDark ? McPalette.deepslate : McPalette.dirt,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: words.isEmpty
          ? EmptyState(
              title: '这个月还没有关键词',
              subtitle: '完成一些任务后，词云才会生成',
              pixelIcon: PxIcon.cloud,
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SectionTitle('本月统计'),
                PixelCard(
                  child: Column(
                    children: [
                      _statRow('本月完成任务', '$completed 个', PxIcon.sword, sub),
                      const PixelDivider(),
                      _statRow('专注总时长', stats.focusText, PxIcon.clock, sub),
                      const PixelDivider(),
                      _statRow('最高频关键词', top5, PxIcon.cloud, sub),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SectionTitle('关键词云'),
                RepaintBoundary(
                  key: _boundaryKey,
                  child: PixelCard(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 12,
                      alignment: WrapAlignment.center,
                      children: [
                        for (final w in _cloudWords(words))
                          Text(
                            w.word,
                            style: w.latin
                                ? pixelFont(size: w.fontSize, color: w.color)
                                : bodyFont(
                                    size: w.fontSize,
                                    color: w.color,
                                    weight: FontWeight.bold,
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SectionTitle('操作'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    PixelButton(
                      label: '💬 写下本月复盘',
                      usePixelFont: false,
                      fontSize: 10,
                      pixelIcon: PxIcon.bubble,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 10),
                      color: isDark ? McPalette.deepslateLight : McPalette.dirt,
                      onPressed: _writeReview,
                    ),
                    PixelButton(
                      label: 'PNG',
                      pixelIcon: PxIcon.export,
                      fontSize: 9,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      color: McPalette.accent,
                      onPressed: _exportPng,
                    ),
                    PixelButton(
                      label: 'TXT',
                      pixelIcon: PxIcon.export,
                      fontSize: 9,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      color: isDark ? McPalette.xpGreen : McPalette.grass,
                      onPressed: _exportTxt,
                    ),
                    PixelButton(
                      label: 'Markdown',
                      pixelIcon: PxIcon.export,
                      fontSize: 9,
                      usePixelFont: false,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      color: McPalette.gold,
                      onPressed: _exportMarkdown,
                    ),
                    PixelButton(
                      label: 'SVG',
                      pixelIcon: PxIcon.export,
                      fontSize: 9,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      color: kTaskColors[5].color,
                      onPressed: _exportSvg,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'PNG 为词云截图（2 倍分辨率）；SVG 为矢量图，可用浏览器打开',
                  style: bodyFont(size: 10, color: sub),
                ),
                const SizedBox(height: 24),
              ],
            ),
    );
  }

  Widget _statRow(String label, String value, int icon, Color sub) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          PixelIcon(icon: icon, size: 14, color: McPalette.lavaOrange),
          const SizedBox(width: 10),
          Text(label, style: bodyFont(size: 13)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.right,
              style: pixelFont(size: 9),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------- 复盘 ----------------

  Future<void> _writeReview() async {
    final app = context.read<AppModel>();
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReviewEditorPage(
        type: 'monthly',
        dateKey: app.monthlyKey(widget.month),
      ),
    ));
    if (mounted) setState(() {}); // 刷新复盘文本（Markdown 导出会用到）
  }

  // ---------------- 导出 ----------------

  Future<void> _exportPng() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final ro = _boundaryKey.currentContext?.findRenderObject();
      if (ro is! RenderRepaintBoundary) {
        throw StateError('词云尚未渲染完成');
      }
      final image = await ro.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ImageByteFormat.png);
      if (data == null) throw StateError('PNG 编码失败');
      await IoService.saveFile(
        '$_fileBase.png',
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
      messenger.showSnackBar(const SnackBar(content: Text('✅ PNG 词云已导出')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('⚠ 这个宝箱打不开，请重试')));
    }
  }

  Future<void> _exportTxt() async {
    final app = context.read<AppModel>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final words = app.wordFrequency(widget.month);
      final stats = _monthStats(app);
      final buf = StringBuffer();
      buf.writeln('MC Pixel Todo 词频统计 - $_monthLabel');
      buf.writeln('================================');
      buf.writeln('本月完成任务: ${app.completedCountInMonth(widget.month)} 个');
      buf.writeln('专注总时长: ${stats.focusText}');
      buf.writeln('高频关键词: ${words.take(5).map((e) => e.$1).join('、')}');
      buf.writeln();
      buf.writeln('词频列表:');
      for (final (w, f) in words) {
        buf.writeln('$w ×$f');
      }
      await IoService.saveFile('$_fileBase.txt', buf.toString());
      messenger.showSnackBar(const SnackBar(content: Text('✅ TXT 词频已导出')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('⚠ 这个宝箱打不开，请重试')));
    }
  }

  Future<void> _exportMarkdown() async {
    final app = context.read<AppModel>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final words = app.wordFrequency(widget.month);
      final stats = _monthStats(app);
      final review = app.reviewOf('monthly', app.monthlyKey(widget.month));
      final buf = StringBuffer();
      buf.writeln('# $_monthLabel 效率词云');
      buf.writeln();
      buf.writeln('## 本月统计');
      buf.writeln('- 完成任务：${app.completedCountInMonth(widget.month)} 个');
      buf.writeln('- 专注总时长：${stats.focusText}');
      buf.writeln(
          '- 高频关键词：${words.take(5).map((e) => e.$1).join('、')}');
      buf.writeln();
      buf.writeln('## 词频排行');
      buf.writeln();
      buf.writeln('| 排名 | 关键词 | 频次 |');
      buf.writeln('| --- | --- | --- |');
      for (var i = 0; i < words.length; i++) {
        buf.writeln('| ${i + 1} | ${words[i].$1} | ${words[i].$2} |');
      }
      buf.writeln();
      buf.writeln('## 本月复盘');
      buf.writeln();
      buf.writeln(review?.text.isNotEmpty == true ? review!.text : '（尚未写下复盘）');
      await IoService.saveFile('$_fileBase.md', buf.toString());
      messenger.showSnackBar(const SnackBar(content: Text('✅ Markdown 已导出')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('⚠ 这个宝箱打不开，请重试')));
    }
  }

  Future<void> _exportSvg() async {
    final app = context.read<AppModel>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final svg = _buildSvg(app.wordFrequency(widget.month));
      await IoService.saveFile('$_fileBase.svg', svg);
      messenger.showSnackBar(const SnackBar(content: Text('✅ SVG 词云已导出')));
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('⚠ 这个宝箱打不开，请重试')));
    }
  }

  // ---------------- SVG 生成 ----------------

  /// 手工拼 SVG：与页面相同的字号/颜色规则，TextPainter 精确测宽后逐行居中排布
  String _buildSvg(List<(String, int)> words) {
    const canvasW = 760.0;
    const pad = 28.0;
    const spacing = 10.0;
    final maxTextW = canvasW - pad * 2;
    final cloud = _cloudWords(words);

    // TextPainter 精确测量每个词的宽度
    final widths = <double>[];
    for (final w in cloud) {
      final tp = TextPainter(
        text: TextSpan(
          text: w.word,
          style: w.latin
              ? pixelFont(size: w.fontSize)
              : bodyFont(size: w.fontSize, weight: FontWeight.bold),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      widths.add(tp.width);
    }

    // 逐行排布
    final rows = <List<int>>[];
    var currentRow = <int>[];
    var rowW = 0.0;
    for (var i = 0; i < cloud.length; i++) {
      final add = currentRow.isEmpty ? widths[i] : spacing + widths[i];
      if (currentRow.isNotEmpty && rowW + add > maxTextW) {
        rows.add(currentRow);
        currentRow = <int>[i];
        rowW = widths[i];
      } else {
        currentRow.add(i);
        rowW += add;
      }
    }
    if (currentRow.isNotEmpty) rows.add(currentRow);

    // 生成 <text> 元素
    final body = StringBuffer();
    var y = pad;
    for (final row in rows) {
      final rowMaxFs = row
          .map((i) => cloud[i].fontSize)
          .reduce(math.max);
      final rowH = rowMaxFs * 1.7 + 8;
      final totalW = row.fold<double>(0, (acc, i) => acc + widths[i]) +
          spacing * (row.length - 1);
      var x = (canvasW - totalW) / 2;
      final centerY = y + rowH / 2;
      for (final i in row) {
        final w = cloud[i];
        final fy = centerY + w.fontSize * 0.35;
        final family = w.latin
            ? "'Press Start 2P', monospace"
            : "'Microsoft YaHei', 'PingFang SC', sans-serif";
        body.writeln(
            '<text x="${x.toStringAsFixed(1)}" y="${fy.toStringAsFixed(1)}" '
            'font-size="${w.fontSize.toStringAsFixed(1)}" '
            'fill="${_hex(w.color)}" font-family="$family"'
            '${w.latin ? '' : ' font-weight="bold"'}>${_xmlEscape(w.word)}</text>');
        x += widths[i] + spacing;
      }
      y += rowH;
    }
    final canvasH = y + pad;

    const bg = '#F2F0E4'; // SVG 固定浅色卡片底，任何环境打开都清晰
    return '<svg xmlns="http://www.w3.org/2000/svg" width="${canvasW.toStringAsFixed(0)}" '
        'height="${canvasH.toStringAsFixed(0)}" viewBox="0 0 ${canvasW.toStringAsFixed(0)} ${canvasH.toStringAsFixed(0)}">\n'
        '<rect width="100%" height="100%" fill="$bg" stroke="#757575" stroke-width="4"/>\n'
        '$body</svg>\n';
  }

  String _hex(Color c) =>
      '#${(c.value & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  String _xmlEscape(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;');

  // ---------------- 工具 ----------------

  StatsSummary _monthStats(AppModel app) {
    final start = DateTime(widget.month.year, widget.month.month, 1);
    final end = DateTime(widget.month.year, widget.month.month + 1, 0);
    return app.statsForRange(start, end);
  }
}
