import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import '../../core/palette.dart';
import '../../core/theme.dart';

// ============ 像素风图表组件库（CustomPaint 自绘） ============
// 柱状图 / 折线图 / 日历热力图：方块像素质感，自动适配明暗主题

// ---------- 通用绘制工具 ----------

/// 居中绘制单行文本（超宽省略）
void _paintTextCentered(
  Canvas canvas,
  String text,
  double cx,
  double top, {
  double maxWidth = double.infinity,
  required TextStyle style,
}) {
  final tp = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
    ellipsis: '...',
  )..layout(maxWidth: maxWidth);
  tp.paint(canvas, Offset(cx - tp.width / 2, top));
}

/// 数值格式化：整数直接显示，小数保留一位
String _fmtNum(double v) {
  if ((v - v.roundToDouble()).abs() < 0.05) return v.round().toString();
  return v.toStringAsFixed(1);
}

// ============================================================
// 像素柱状图：方块堆叠柱身 + 顶部数值标签 + 底部分类标签
// ============================================================

class PixelBarChart extends StatelessWidget {
  final List<(String, double)> data; // (标签, 数值)
  final Color? color; // 柱子颜色
  final Color? labelColor; // 底部标签颜色
  final Color? valueColor; // 顶部数值颜色
  final double height;
  final String valueSuffix; // 数值后缀，如 'h'
  final int maxLabels; // 底部/顶部标签最多同时显示个数

  const PixelBarChart({
    super.key,
    required this.data,
    this.color,
    this.labelColor,
    this.valueColor,
    this.height = 180,
    this.valueSuffix = '',
    this.maxLabels = 12,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _PixelBarChartPainter(
          data: data,
          barColor:
              color ?? (isDark ? McPalette.xpGreen : McPalette.grass),
          labelColor: labelColor ?? sub,
          valueColor: valueColor ??
              (isDark ? McPalette.lavaOrange : McPalette.accent),
          maxLabels: maxLabels,
          valueSuffix: valueSuffix,
        ),
      ),
    );
  }
}

class _PixelBarChartPainter extends CustomPainter {
  final List<(String, double)> data;
  final Color barColor;
  final Color labelColor;
  final Color valueColor;
  final int maxLabels;
  final String valueSuffix;

  _PixelBarChartPainter({
    required this.data,
    required this.barColor,
    required this.labelColor,
    required this.valueColor,
    required this.maxLabels,
    required this.valueSuffix,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final n = data.length;
    const labelH = 18.0;
    const valueH = 15.0;
    final baseY = size.height - labelH;
    final plotH = baseY - valueH;
    if (plotH <= 0) return;

    final slotW = size.width / n;
    final barW = slotW * 0.56 > 26 ? 26.0 : slotW * 0.56;
    final cell = barW.clamp(6.0, 12.0).toDouble();

    var maxV = 0.0;
    for (final e in data) {
      if (e.$2 > maxV) maxV = e.$2;
    }
    if (maxV <= 0) maxV = 1.0;

    // 标签太密时隔几个显示一个
    final every = n <= maxLabels ? 1 : (n / maxLabels).ceil();
    bool showLabel(int i) => i % every == 0 || i == n - 1;

    // 底部基线
    canvas.drawRect(
      Rect.fromLTWH(0, baseY, size.width, 2),
      Paint()..color = labelColor.withOpacity(0.45),
    );

    final totalCells = (plotH / cell).floor();
    for (var i = 0; i < n; i++) {
      final label = data[i].$1;
      final v = data[i].$2;
      final cx = slotW * (i + 0.5);
      final ratio = v <= 0 ? 0.0 : (v / maxV).clamp(0.0, 1.0);

      // 方块堆叠柱（按格数取整，至少一格）
      var filled = totalCells == 0 ? 0 : (ratio * totalCells).ceil();
      if (v > 0 && filled == 0) filled = 1;
      if (filled > totalCells) filled = totalCells;

      for (var j = 0; j < filled; j++) {
        final y = baseY - (j + 1) * cell + 1; // +1 留出格间缝隙
        final c = j == 0
            ? Color.lerp(barColor, Colors.black, 0.28)!
            : (j % 2 == 1
                ? Color.lerp(barColor, Colors.white, 0.18)!
                : barColor);
        canvas.drawRect(
          Rect.fromLTWH(cx - barW / 2, y, barW, cell - 1),
          Paint()..color = c,
        );
      }

      // 顶部数值标签
      if (v > 0 && showLabel(i)) {
        _paintTextCentered(
          canvas,
          _fmtNum(v) + valueSuffix,
          cx,
          baseY - filled * cell - 13,
          maxWidth: slotW,
          style: pixelFont(size: 8, color: valueColor),
        );
      }
      // 底部分类标签
      if (showLabel(i)) {
        _paintTextCentered(
          canvas,
          label,
          cx,
          size.height - labelH + 4,
          maxWidth: slotW,
          style: pixelFont(size: 8, color: labelColor),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PixelBarChartPainter old) =>
      old.data != data ||
      old.barColor != barColor ||
      old.labelColor != labelColor ||
      old.valueColor != valueColor ||
      old.maxLabels != maxLabels ||
      old.valueSuffix != valueSuffix;
}

// ============================================================
// 像素折线图：阶梯式连线 + 方块节点
// ============================================================

class PixelLineChart extends StatelessWidget {
  final List<(String, double)> data; // (标签, 数值)
  final Color? color; // 折线颜色
  final Color? labelColor;
  final Color? valueColor;
  final double height;
  final int maxLabels;

  const PixelLineChart({
    super.key,
    required this.data,
    this.color,
    this.labelColor,
    this.valueColor,
    this.height = 170,
    this.maxLabels = 12,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _PixelLineChartPainter(
          data: data,
          lineColor: color ?? (isDark ? McPalette.lavaOrange : McPalette.dirt),
          labelColor: labelColor ?? sub,
          valueColor: valueColor ??
              (isDark ? McPalette.lavaOrange : McPalette.accent),
          maxLabels: maxLabels,
        ),
      ),
    );
  }
}

class _PixelLineChartPainter extends CustomPainter {
  final List<(String, double)> data;
  final Color lineColor;
  final Color labelColor;
  final Color valueColor;
  final int maxLabels;

  _PixelLineChartPainter({
    required this.data,
    required this.lineColor,
    required this.labelColor,
    required this.valueColor,
    required this.maxLabels,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;
    final n = data.length;
    const labelH = 18.0;
    const valueH = 15.0;
    final baseY = size.height - labelH;
    final plotH = baseY - valueH;
    if (plotH <= 0) return;

    final slotW = size.width / n;

    var maxV = 0.0;
    for (final e in data) {
      if (e.$2 > maxV) maxV = e.$2;
    }
    if (maxV <= 0) maxV = 1.0;

    // 各点坐标
    final xs = <double>[];
    final ys = <double>[];
    for (var i = 0; i < n; i++) {
      xs.add(slotW * (i + 0.5));
      ys.add(baseY - (data[i].$2 / maxV) * plotH);
    }

    // 底部基线
    canvas.drawRect(
      Rect.fromLTWH(0, baseY, size.width, 2),
      Paint()..color = labelColor.withOpacity(0.45),
    );

    // 阶梯式连线：先横后竖
    if (n > 1) {
      final path = Path()..moveTo(xs[0], ys[0]);
      for (var i = 1; i < n; i++) {
        path.lineTo(xs[i], ys[i - 1]);
        path.lineTo(xs[i], ys[i]);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.square,
      );
    }

    final every = n <= maxLabels ? 1 : (n / maxLabels).ceil();
    bool showLabel(int i) => i % every == 0 || i == n - 1;

    for (var i = 0; i < n; i++) {
      // 方块节点：深色描边 + 亮色内芯
      canvas.drawRect(
        Rect.fromCenter(center: Offset(xs[i], ys[i]), width: 9, height: 9),
        Paint()..color = Color.lerp(lineColor, Colors.black, 0.4)!,
      );
      canvas.drawRect(
        Rect.fromCenter(center: Offset(xs[i], ys[i]), width: 5, height: 5),
        Paint()..color = lineColor,
      );
      // 数值标签（仅在值 > 0 且不密集时）
      if (data[i].$2 > 0 && showLabel(i)) {
        _paintTextCentered(
          canvas,
          _fmtNum(data[i].$2),
          xs[i],
          math.max(0.0, ys[i] - 21),
          maxWidth: slotW,
          style: pixelFont(size: 8, color: valueColor),
        );
      }
      // 底部分类标签
      if (showLabel(i)) {
        _paintTextCentered(
          canvas,
          data[i].$1,
          xs[i],
          size.height - labelH + 4,
          maxWidth: slotW,
          style: pixelFont(size: 8, color: labelColor),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PixelLineChartPainter old) =>
      old.data != data ||
      old.lineColor != lineColor ||
      old.labelColor != labelColor ||
      old.valueColor != valueColor ||
      old.maxLabels != maxLabels;
}

// ============================================================
// 日历热力图：最近 N 周 x 7 的方块格子（Minecraft 经验绿配色）
// ============================================================

class PixelHeatMap extends StatelessWidget {
  final List<(DateTime, int)> data; // 每日数值（稀疏或连续均可）
  final int weeks; // 列数（最近多少周）
  final double cellSize; // 每个方块边长
  final bool showWeekdayLabels; // 左侧星期标签
  final bool showMonthLabels; // 顶部月份标签
  final bool showLegend; // 底部深浅图例
  final Color? emptyColor; // 无数据格子颜色

  const PixelHeatMap({
    super.key,
    required this.data,
    this.weeks = 12,
    this.cellSize = 13,
    this.showWeekdayLabels = true,
    this.showMonthLabels = true,
    this.showLegend = true,
    this.emptyColor,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const gap = 3.0;
    final labelW = showWeekdayLabels ? 22.0 : 0.0;
    final monthH = showMonthLabels ? 16.0 : 0.0;
    final legendH = showLegend ? 20.0 : 0.0;
    final gridW = weeks * (cellSize + gap) - gap;
    final gridH = 7 * (cellSize + gap) - gap;

    // 以「本周一」为右端点，向前推 weeks 周
    final today = DateTime.now();
    final day0 = DateTime(today.year, today.month, today.day);
    final thisMonday = day0.subtract(Duration(days: day0.weekday - 1));
    final startMonday =
        thisMonday.subtract(Duration(days: 7 * (weeks - 1)));

    final df = DateFormat('yyyy-MM-dd');
    final values = <String, int>{
      for (final (d, v) in data) df.format(d): v,
    };

    // weeks x 7 网格（行 = 周一..周日）
    final grid = List.generate(weeks, (w) {
      return List.generate(7, (wd) {
        final day = startMonday.add(Duration(days: w * 7 + wd));
        return values[df.format(day)] ?? 0;
      });
    });

    var maxV = 0;
    for (final row in grid) {
      for (final v in row) {
        if (v > maxV) maxV = v;
      }
    }

    // 月份标注：每周一的月份发生变化时记录
    final monthMarks = <(int, String)>[];
    var lastMonth = -1;
    for (var w = 0; w < weeks; w++) {
      final monday = startMonday.add(Duration(days: w * 7));
      if (monday.month != lastMonth) {
        monthMarks.add((w, '${monday.month}月'));
        lastMonth = monday.month;
      }
    }
    // 首列标注与第二个月标注相邻时去掉首列，避免重叠
    if (monthMarks.length > 1 && monthMarks[1].$1 - monthMarks[0].$1 < 2) {
      monthMarks.removeAt(0);
    }

    return SizedBox(
      width: labelW + gridW,
      height: monthH + gridH + legendH,
      child: CustomPaint(
        painter: _PixelHeatMapPainter(
          grid: grid,
          maxV: maxV,
          cellSize: cellSize,
          gap: gap,
          labelW: labelW,
          monthH: monthH,
          monthMarks: monthMarks,
          emptyColor: emptyColor ??
              (isDark ? McPalette.deepslate : McPalette.cardAlt),
          textColor: isDark ? McPalette.textSubDark : McPalette.textSub,
        ),
      ),
    );
  }
}

/// 经验绿深浅档位（0 = 空格子）
Color _heatLevelColor(double ratio) {
  if (ratio < 0.3) return const Color(0xFF4E8A28);
  if (ratio < 0.55) return const Color(0xFF6BAF2F);
  if (ratio < 0.8) return const Color(0xFF7FE030);
  return const Color(0xFFA9F16B);
}

class _PixelHeatMapPainter extends CustomPainter {
  final List<List<int>> grid;
  final int maxV;
  final double cellSize;
  final double gap;
  final double labelW;
  final double monthH;
  final List<(int, String)> monthMarks;
  final Color emptyColor;
  final Color textColor;

  _PixelHeatMapPainter({
    required this.grid,
    required this.maxV,
    required this.cellSize,
    required this.gap,
    required this.labelW,
    required this.monthH,
    required this.monthMarks,
    required this.emptyColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final weeks = grid.length;
    final fill = Paint();

    // 星期标签（一 / 三 / 五 / 日）
    const weekdayNames = ['一', '二', '三', '四', '五', '六', '日'];
    if (labelW > 0) {
      for (var wd = 0; wd < 7; wd++) {
        if (wd % 2 == 0) {
          _paintTextCentered(
            canvas,
            weekdayNames[wd],
            labelW / 2,
            monthH + wd * (cellSize + gap) + cellSize / 2 - 6,
            style: bodyFont(size: 9, color: textColor),
          );
        }
      }
    }

    // 格子
    for (var w = 0; w < weeks; w++) {
      for (var wd = 0; wd < 7; wd++) {
        final v = grid[w][wd];
        final x = labelW + w * (cellSize + gap);
        final y = monthH + wd * (cellSize + gap);
        final rect = Rect.fromLTWH(x, y, cellSize, cellSize);
        fill.color = v <= 0
            ? emptyColor
            : _heatLevelColor(maxV > 0 ? v / maxV : 0.0);
        canvas.drawRect(rect, fill);
        // 1px 深色描边，方块像素质感
        canvas.drawRect(
          rect,
          Paint()
            ..color = Colors.black38
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
      }
    }

    // 月份标注
    for (final (w, text) in monthMarks) {
      _paintTextCentered(
        canvas,
        text,
        labelW + w * (cellSize + gap) + cellSize / 2,
        0,
        style: bodyFont(size: 9, color: textColor),
      );
    }

    // 图例：少 □□□□□ 多
    if (monthH + 7 * (cellSize + gap) <= size.height) {
      final legendY = monthH + 7 * (cellSize + gap) + 3;
      var x = labelW;
      final small = cellSize - 4;
      _paintLegendWord(canvas, '少', x - 8, legendY);
      x += 4;
      for (var lv = 0; lv < 5; lv++) {
        fill.color = lv == 0
            ? emptyColor
            : _heatLevelColor(lv / 4);
        canvas.drawRect(
          Rect.fromLTWH(x, legendY, small, small),
          fill,
        );
        canvas.drawRect(
          Rect.fromLTWH(x, legendY, small, small),
          Paint()
            ..color = Colors.black38
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        x += small + 3;
      }
      _paintLegendWord(canvas, '多', x + 2, legendY);
    }
  }

  void _paintLegendWord(Canvas canvas, String text, double x, double y) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: bodyFont(size: 9, color: textColor)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(x, y - 2));
  }

  @override
  bool shouldRepaint(covariant _PixelHeatMapPainter old) =>
      old.grid != grid ||
      old.maxV != maxV ||
      old.cellSize != cellSize ||
      old.emptyColor != emptyColor ||
      old.textColor != textColor;
}
