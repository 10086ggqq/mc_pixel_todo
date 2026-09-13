import 'package:flutter/material.dart';
import 'palette.dart';
import 'theme.dart';

// ============ 像素风基础组件库 ============

// ---------- 像素图标（自绘像素画，避免全部使用 Material Icons） ----------

class PixelIconsData {
  static const List<List<String>> grids = [
    // 0: 镐子（开始专注）
    [
      '............',
      '....######..',
      '...#..##..#.',
      '..#..####..#',
      '.#..##..##..',
      '#..##....##.',
      '....#..#....',
      '.....##.....',
      '.....##.....',
      '.....##.....',
      '.....##.....',
      '....####....',
    ],
    // 1: 宝箱（文件夹）
    [
      '............',
      '.##########.',
      '.#........#.',
      '.##########.',
      '.#...##...#.',
      '.#...##...#.',
      '.#...##...#.',
      '.#........#.',
      '.#........#.',
      '.##########.',
      '............',
      '............',
    ],
    // 2: 剑（待办）
    [
      '..........##',
      '.........###',
      '........####',
      '.......#####',
      '......###.##',
      '.....###..##',
      '..#..##...##',
      '.###.##...#.',
      '..###.....#.',
      '...##....##.',
      '....#..##...',
      '............',
    ],
    // 3: 钻石（四象限）
    [
      '............',
      '....####....',
      '...#....#...',
      '..#......#..',
      '.#........#.',
      '.#........#.',
      '..#......#..',
      '...#....#...',
      '....#..#....',
      '.....##.....',
      '............',
      '............',
    ],
    // 4: 书（可视化/统计）
    [
      '............',
      '.#########..',
      '.#.......#..',
      '.#.......#..',
      '.#.......#..',
      '.#.......#..',
      '.#.......#..',
      '.#.......#..',
      '.#.......#..',
      '.#########..',
      '..########..',
      '............',
    ],
    // 5: 云（词云）
    [
      '............',
      '............',
      '....####....',
      '...######...',
      '..########..',
      '.##########.',
      '.##########.',
      '..########..',
      '............',
      '............',
      '............',
      '............',
    ],
    // 6: 气泡（评论/复盘）
    [
      '............',
      '.##########.',
      '.#........#.',
      '.#........#.',
      '.#........#.',
      '.##########.',
      '...##.......',
      '..##........',
      '.##.........',
      '............',
      '............',
      '............',
    ],
    // 7: 导入（箭头入箱）
    [
      '.....##.....',
      '.....##.....',
      '.....##.....',
      '.....##.....',
      '..#######...',
      '.....##.....',
      '.....##.....',
      '............',
      '.##########.',
      '.#........#.',
      '.##########.',
      '............',
    ],
    // 8: 导出（箭头出箱）
    [
      '.....##.....',
      '.....##.....',
      '..#######...',
      '.....##.....',
      '.....##.....',
      '.....##.....',
      '.....##.....',
      '............',
      '.##########.',
      '.#........#.',
      '.##########.',
      '............',
    ],
    // 9: 齿轮（设置）
    [
      '............',
      '....#..#....',
      '...######...',
      '...######...',
      '..##.##.##..',
      '.###....###.',
      '.###....###.',
      '..##.##.##..',
      '...######...',
      '...######...',
      '....#..#....',
      '............',
    ],
    // 10: 星星（XP）
    [
      '............',
      '.....##.....',
      '.....##.....',
      '....####....',
      '..########..',
      '...######...',
      '....####....',
      '...##..##...',
      '...#....#...',
      '............',
      '............',
      '............',
    ],
    // 11: 奖杯（成就）
    [
      '............',
      '.##########.',
      '.#........#.',
      '.#........#.',
      '..#......#..',
      '...#....#...',
      '....#..#....',
      '.....##.....',
      '.....##.....',
      '...######...',
      '..########..',
      '............',
    ],
    // 12: 时钟（计时）
    [
      '............',
      '....####....',
      '...#....#...',
      '..#..##..#..',
      '..#..##..#..',
      '..#......#..',
      '..#......#..',
      '...#....#...',
      '....####....',
      '............',
      '............',
      '............',
    ],
    // 13: 火焰（连击）
    [
      '............',
      '.....##.....',
      '....###.....',
      '....####....',
      '...#####....',
      '...######...',
      '..########..',
      '..########..',
      '..########..',
      '...######...',
      '....####....',
      '............',
    ],
  ];
}

/// 像素图标编号常量
class PxIcon {
  static const pickaxe = 0;
  static const chest = 1;
  static const sword = 2;
  static const diamond = 3;
  static const book = 4;
  static const cloud = 5;
  static const bubble = 6;
  static const import = 7;
  static const export = 8;
  static const gear = 9;
  static const star = 10;
  static const trophy = 11;
  static const clock = 12;
  static const flame = 13;
}

class PixelIcon extends StatelessWidget {
  final int icon;
  final double size;
  final Color? color;

  const PixelIcon({super.key, required this.icon, this.size = 20, this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _PixelIconPainter(PixelIconsData.grids[icon % PixelIconsData.grids.length],
          color ?? DefaultTextStyle.of(context).style.color ?? Colors.black),
    );
  }
}

class _PixelIconPainter extends CustomPainter {
  final List<String> grid;
  final Color color;
  _PixelIconPainter(this.grid, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final n = grid.length;
    final cell = size.width / 12;
    final paint = Paint()..color = color..style = PaintingStyle.fill;
    for (int y = 0; y < n && y < 12; y++) {
      final row = grid[y];
      for (int x = 0; x < row.length && x < 12; x++) {
        if (row[x] == '#') {
          canvas.drawRect(
            Rect.fromLTWH(x * cell, y * cell, cell, cell),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PixelIconPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.grid != grid;
}

// ---------- 像素按钮 ----------

class PixelButton extends StatefulWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final Color? textColor;
  final double? fontSize;
  final bool usePixelFont;
  final IconData? materialIcon;
  final int? pixelIcon;
  final EdgeInsets padding;
  final double? minWidth;

  const PixelButton({
    super.key,
    required this.label,
    this.onPressed,
    this.color,
    this.textColor,
    this.fontSize,
    this.usePixelFont = true,
    this.materialIcon,
    this.pixelIcon,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    this.minWidth,
  });

  @override
  State<PixelButton> createState() => _PixelButtonState();
}

class _PixelButtonState extends State<PixelButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color base = widget.color ??
        (isDark ? McPalette.deepslateLight : McPalette.grass);
    if (widget.onPressed == null) {
      base = isDark ? McPalette.deepslate : McPalette.stone;
    }
    final light = Color.lerp(base, Colors.white, 0.35)!;
    final dark = Color.lerp(base, Colors.black, 0.4)!;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.pixelIcon != null) ...[
          PixelIcon(icon: widget.pixelIcon!, size: (widget.fontSize ?? 12) + 6, color: widget.textColor ?? Colors.white),
          const SizedBox(width: 8),
        ],
        if (widget.materialIcon != null) ...[
          Icon(widget.materialIcon, size: (widget.fontSize ?? 12) + 8, color: widget.textColor ?? Colors.white),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: widget.usePixelFont
              ? Text(
                  widget.label,
                  overflow: TextOverflow.ellipsis,
                  style: pixelFont(
                    size: widget.fontSize ?? 12,
                    color: widget.textColor ?? Colors.white,
                  ),
                )
              : Text(
                  widget.label,
                  overflow: TextOverflow.ellipsis,
                  style: bodyFont(
                    size: (widget.fontSize ?? 12) + 2,
                    color: widget.textColor ?? Colors.white,
                    weight: FontWeight.bold,
                  ),
                ),
        ),
      ],
    );

    final inner = Container(
      padding: widget.padding,
      constraints: widget.minWidth != null ? BoxConstraints(minWidth: widget.minWidth!) : null,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: base,
        border: Border(
          top: BorderSide(color: light, width: 3),
          left: BorderSide(color: light, width: 3),
          right: BorderSide(color: dark, width: 3),
          bottom: BorderSide(color: dark, width: 3),
        ),
      ),
      child: content,
    );

    return MouseRegion(
      cursor: widget.onPressed != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.forbidden,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onPressed,
        child: Transform.translate(
          offset: _pressed ? const Offset(1, 2) : Offset.zero,
          child: Opacity(opacity: _pressed ? 0.9 : 1, child: inner),
        ),
      ),
    );
  }
}

// ---------- 像素卡片 / 面板 ----------

class PixelCard extends StatelessWidget {
  final Widget child;
  final Color? color;
  final EdgeInsets padding;
  final EdgeInsets? margin;
  final Color? borderColor;
  final double borderWidth;

  const PixelCard({
    super.key,
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(12),
    this.margin,
    this.borderColor,
    this.borderWidth = 3,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = color ?? (isDark ? McPalette.cardDark : McPalette.card);
    final border = borderColor ??
        (isDark ? McPalette.deepslateLight : McPalette.stoneDark);
    final light = Color.lerp(bg, Colors.white, 0.18)!;

    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: bg,
        border: Border(
          top: BorderSide(color: light, width: borderWidth),
          left: BorderSide(color: light, width: borderWidth),
          right: BorderSide(color: border, width: borderWidth),
          bottom: BorderSide(color: border, width: borderWidth),
        ),
      ),
      child: child,
    );
  }
}

/// 区块标题（带像素方块装饰）
class SectionTitle extends StatelessWidget {
  final String text;
  final Color? color;
  const SectionTitle(this.text, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = color ?? (isDark ? McPalette.textDark : McPalette.text);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            color: isDark ? McPalette.lavaOrange : McPalette.grass,
          ),
          const SizedBox(width: 8),
          Text(text, style: pixelFont(size: 11, color: c)),
        ],
      ),
    );
  }
}

// ---------- XP 经验条 ----------

class XpBar extends StatelessWidget {
  final int value;
  final int max;
  final double height;
  final bool showText;

  const XpBar({
    super.key,
    required this.value,
    required this.max,
    this.height = 14,
    this.showText = true,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = max <= 0 ? 0.0 : (value / max).clamp(0.0, 1.0);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? McPalette.deepslate : McPalette.stone;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: height,
          decoration: BoxDecoration(
            color: bg,
            border: Border.all(color: Colors.black38, width: 2),
          ),
          child: Stack(
            children: [
              // 分段填充，模拟 MC 经验条
              LayoutBuilder(builder: (context, c) {
                final segs = (c.maxWidth / 8).floor();
                final filled = (segs * ratio).round();
                return Row(
                  children: List.generate(segs, (i) {
                    return Container(
                      width: 8,
                      margin: const EdgeInsets.symmetric(vertical: 2, horizontal: 0),
                      decoration: BoxDecoration(
                        color: i < filled
                            ? (i % 2 == 0 ? McPalette.xpGreen : const Color(0xFF9FF05A))
                            : Colors.transparent,
                        border: const Border(
                          right: BorderSide(color: Colors.black12, width: 1),
                        ),
                      ),
                    );
                  }),
                );
              }),
            ],
          ),
        ),
        if (showText) ...[
          const SizedBox(height: 4),
          Text(
            '$value / $max XP',
            style: pixelFont(size: 9, color: const Color(0xFF7FE030)),
          ),
        ],
      ],
    );
  }
}

// ---------- 空状态 ----------

class EmptyState extends StatelessWidget {
  final String title;
  final String subtitle;
  final String? buttonLabel;
  final VoidCallback? onButton;
  final int? pixelIcon;

  const EmptyState({
    super.key,
    required this.title,
    required this.subtitle,
    this.buttonLabel,
    this.onButton,
    this.pixelIcon,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            PixelIcon(
              icon: pixelIcon ?? PxIcon.chest,
              size: 56,
              color: isDark ? McPalette.deepslateLight : McPalette.stone,
            ),
            const SizedBox(height: 20),
            Text(title,
                style: bodyFont(
                    size: 17,
                    weight: FontWeight.bold,
                    color: isDark ? McPalette.textDark : McPalette.text)),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: bodyFont(
                  size: 13,
                  color: isDark ? McPalette.textSubDark : McPalette.textSub),
            ),
            if (buttonLabel != null) ...[
              const SizedBox(height: 20),
              PixelButton(
                label: buttonLabel!,
                onPressed: onButton,
                color: isDark ? McPalette.lavaOrange : McPalette.grass,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ---------- 像素对话框 ----------

Future<T?> showPixelDialog<T>({
  required BuildContext context,
  required Widget child,
  String? title,
  double width = 420,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  // 窄屏自适应：对话框不超出屏幕（两侧各留 24）
  final screenW = MediaQuery.of(context).size.width;
  final effectiveWidth =
      width < screenW - 48 ? width : screenW - 48;
  return showDialog<T>(
    context: context,
    barrierColor: Colors.black54,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(
          horizontal: 24, vertical: 24),
      child: Container(
        width: effectiveWidth,
        constraints: const BoxConstraints(maxHeight: 640),
        decoration: BoxDecoration(
          color: isDark ? McPalette.cardDark : McPalette.card,
          border: Border.all(
            color: isDark ? McPalette.deepslateLight : McPalette.stoneDark,
            width: 4,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (title != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? McPalette.obsidian : McPalette.dirt,
                  border: const Border(
                    bottom: BorderSide(color: Colors.black38, width: 3),
                  ),
                ),
                child: Text(
                  title,
                  style: pixelFont(size: 12, color: Colors.white),
                ),
              ),
            Flexible(child: SingleChildScrollView(child: child)),
          ],
        ),
      ),
    ),
  );
}

// ---------- 通用小组件 ----------

class StatChip extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const StatChip({super.key, required this.label, required this.value, this.valueColor});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PixelCard(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: bodyFont(
                  size: 11,
                  color: isDark ? McPalette.textSubDark : McPalette.textSub)),
          const SizedBox(height: 4),
          Text(value,
              style: pixelFont(size: 12, color: valueColor ?? (isDark ? McPalette.lavaOrange : McPalette.accent))),
        ],
      ),
    );
  }
}

/// 像素进度条（草方块风格）
class PixelProgress extends StatelessWidget {
  final double ratio; // 0-1
  final double height;
  final Color? color;

  const PixelProgress({super.key, required this.ratio, this.height = 10, this.color});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: isDark ? McPalette.deepslate : McPalette.stone,
        border: Border.all(color: Colors.black38, width: 2),
      ),
      child: FractionallySizedBox(
        alignment: Alignment.centerLeft,
        widthFactor: ratio.clamp(0.0, 1.0),
        child: Container(color: color ?? McPalette.grass),
      ),
    );
  }
}

/// 像素颜色选择器
class ColorPickerRow extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onChanged;
  const ColorPickerRow({super.key, required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: List.generate(kTaskColors.length, (i) {
        final c = kTaskColors[i];
        final isSel = i == selected;
        return GestureDetector(
          onTap: () => onChanged(i),
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: c.color,
              border: Border.all(
                color: isSel ? Colors.white : Colors.black38,
                width: isSel ? 3 : 2,
              ),
            ),
            child: isSel
                ? const Icon(Icons.check, color: Colors.white, size: 20)
                : null,
          ),
        );
      }),
    );
  }
}

/// 四象限颜色选择器：红/黄/蓝/绿 与象限 I-IV、优先级固定绑定
/// 红=I 紧急 / 黄=II 高 / 蓝=III 较高 / 绿=IV 普通
class QuadrantColorPicker extends StatelessWidget {
  final int selected; // 0-3
  final ValueChanged<int> onChanged;
  const QuadrantColorPicker(
      {super.key, required this.selected, required this.onChanged});

  /// 优先级名称：与颜色索引一一对应（红紧急 黄高 蓝较高 绿普通）
  static const List<String> _priorityNames = ['紧急', '高', '较高', '普通'];

  @override
  Widget build(BuildContext context) {
    final sub = Theme.of(context).brightness == Brightness.dark
        ? McPalette.textSubDark
        : McPalette.textSub;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (var i = 0; i < kTaskQuadrantColors.length; i++)
          GestureDetector(
            onTap: () => onChanged(i),
            child: SizedBox(
              width: 86,
              child: Column(
                children: [
                  Container(
                    height: 34,
                    decoration: BoxDecoration(
                      color: kTaskQuadrantColors[i].color,
                      border: Border.all(
                        color: i == selected ? Colors.white : Colors.black38,
                        width: i == selected ? 3 : 2,
                      ),
                    ),
                    child: i == selected
                        ? const Icon(Icons.check,
                            color: Colors.white, size: 20)
                        : null,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${kTaskQuadrantColors[i].name}·${kQuadrantNames[i + 1]}·${_priorityNames[i]}',
                    textAlign: TextAlign.center,
                    style: bodyFont(size: 9, color: sub),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// 像素分隔线
class PixelDivider extends StatelessWidget {
  const PixelDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      height: 2,
      color: isDark ? McPalette.deepslateLight : McPalette.stone,
    );
  }
}

/// 带图标的像素标签
class PixelTag extends StatelessWidget {
  final String text;
  final Color color;
  const PixelTag(this.text, this.color, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color.withOpacity(0.2), border: Border.all(color: color, width: 1.5)),
      child: Text(text, style: bodyFont(size: 11, color: color, weight: FontWeight.bold)),
    );
  }
}

// ---------- 「移动到文件夹」选择弹窗 ----------

/// 目标文件夹选项：id 为 null 表示「无文件夹」。
class MoveFolderOption {
  final String? id;
  final String label;
  final int count;
  final Color? color;
  const MoveFolderOption({
    required this.id,
    required this.label,
    required this.count,
    this.color,
  });
}

/// 像素风「移动到文件夹」选择弹窗。
///
/// - 与文件夹侧栏同一套视觉：彩色方块 + 名称 + 数量徽标
/// - [currentId] 为当前所在文件夹，会在列表中以「当前」标记并禁用，
///   点击不做任何操作（满足「同文件夹不执行任何操作」的要求）
/// - 返回选中的文件夹 id；`null` 表示无文件夹；用户取消时返回
///   [MoveFolderResult.cancel]
///
/// 之所以用包装类型而不是直接返回 `String?`，是因为 `null` 本身是合法
/// 目标（无文件夹），需要区分「选了无文件夹」和「取消」。
class MoveFolderResult {
  final String? folderId;
  final bool isCancelled;
  const MoveFolderResult({this.folderId, this.isCancelled = false});

  /// 表示用户取消选择
  static const MoveFolderResult cancel =
      MoveFolderResult(isCancelled: true);
}

Future<MoveFolderResult> showMoveFolderDialog({
  required BuildContext context,
  required List<MoveFolderOption> options,
  required String? currentId,
  String title = '移动到文件夹',
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final result = await showPixelDialog<MoveFolderResult>(
    context: context,
    title: title,
    width: 380,
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: options.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '还没有可用的文件夹，先去左侧新建一个吧。',
                style: bodyFont(
                    size: 13,
                    color: isDark ? McPalette.textSubDark : McPalette.textSub),
              ),
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < options.length; i++)
                  _MoveOptionTile(
                    option: options[i],
                    isCurrent: options[i].id == currentId,
                    index: i,
                    isDark: isDark,
                  ),
              ],
            ),
    ),
  );
  return result ?? MoveFolderResult.cancel;
}

class _MoveOptionTile extends StatefulWidget {
  final MoveFolderOption option;
  final bool isCurrent;
  final int index;
  final bool isDark;

  const _MoveOptionTile({
    required this.option,
    required this.isCurrent,
    required this.index,
    required this.isDark,
  });

  @override
  State<_MoveOptionTile> createState() => _MoveOptionTileState();
}

class _MoveOptionTileState extends State<_MoveOptionTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    // 逐项错峰淡入 + 轻微下移，营造像素面板逐格点亮的过渡
    final delay = Duration(milliseconds: 30 * widget.index);
    Future.delayed(delay, () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final sub = isDark ? McPalette.textSubDark : McPalette.textSub;
    final dot = widget.option.color;

    final bg = widget.isCurrent
        ? (isDark ? McPalette.deepslateLight : McPalette.grass)
        : (_hovered
            ? (isDark ? McPalette.deepslateLight : McPalette.card)
            : (isDark ? McPalette.cardAltDark : McPalette.cardAlt));
    final fg = widget.isCurrent
        ? Colors.white
        : (isDark ? McPalette.textDark : McPalette.text);

    return FadeTransition(
      opacity: _ctrl,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, -0.12), end: Offset.zero)
            .animate(CurvedAnimation(
                parent: _ctrl, curve: Curves.easeOutBack)),
        child: MouseRegion(
          cursor: widget.isCurrent
              ? SystemMouseCursors.forbidden
              : SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: GestureDetector(
            onTap: widget.isCurrent
                ? null
                : () => Navigator.of(context).pop(
                    MoveFolderResult(folderId: widget.option.id)),
            child: Container(
              margin: const EdgeInsets.symmetric(vertical: 4),
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: bg,
                border: Border.all(
                  color: widget.isCurrent
                      ? McPalette.gold
                      : (isDark ? McPalette.deepslateLight : McPalette.stoneDark),
                  width: widget.isCurrent ? 3 : 2,
                ),
              ),
              child: Row(
                children: [
                  if (dot != null) ...[
                    Container(width: 12, height: 12, color: dot),
                    const SizedBox(width: 8),
                  ] else ...[
                    // 「无文件夹」用虚线方块占位，保持左侧对齐一致
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        border: Border.all(
                            color: widget.isCurrent ? Colors.white70 : sub,
                            width: 2),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    child: Text(
                      widget.option.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: bodyFont(
                          size: 13,
                          color: fg,
                          weight: widget.isCurrent
                              ? FontWeight.bold
                              : FontWeight.normal),
                    ),
                  ),
                  if (widget.isCurrent) ...[
                    Text('当前',
                        style: pixelFont(size: 8, color: Colors.white)),
                    const SizedBox(width: 8),
                  ],
                  Text('${widget.option.count}',
                      style: pixelFont(
                          size: 9,
                          color: widget.isCurrent ? Colors.white : sub)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
