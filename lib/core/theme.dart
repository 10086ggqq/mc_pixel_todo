import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'palette.dart';

// ============ Minecraft 像素风主题 ============

/// 像素字体（拉丁/数字），中文回退到系统字体保证不乱码
TextStyle pixelFont({
  double size = 14,
  Color? color,
  FontWeight weight = FontWeight.w400,
  double? height,
  double letterSpacing = 0,
}) {
  return GoogleFonts.pressStart2p(
    textStyle: TextStyle(
      color: color,
      fontSize: size,
      height: height,
      letterSpacing: letterSpacing,
      fontWeight: weight,
      fontFamilyFallback: const [
        'Microsoft YaHei',
        'PingFang SC',
        'sans-serif',
      ],
    ),
  );
}

/// 正文（中文清晰字体）
TextStyle bodyFont({
  double size = 14,
  Color? color,
  FontWeight weight = FontWeight.w400,
  double? height,
}) {
  return TextStyle(
    color: color,
    fontSize: size,
    fontWeight: weight,
    height: height,
    fontFamily: 'Microsoft YaHei',
    fontFamilyFallback: const ['PingFang SC', 'sans-serif'],
  );
}

ThemeData buildMcTheme(Brightness brightness) {
  final isDark = brightness == Brightness.dark;
  final bg = isDark ? McPalette.bgDark : McPalette.bg;
  final card = isDark ? McPalette.cardDark : McPalette.card;
  final text = isDark ? McPalette.textDark : McPalette.text;

  final base = ThemeData(
    useMaterial3: false,
    brightness: brightness,
    scaffoldBackgroundColor: bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: McPalette.accent,
      brightness: brightness,
    ),
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: text,
      displayColor: text,
      fontFamily: 'Microsoft YaHei',
    ),
    // 对话框
    dialogTheme: DialogThemeData(
      backgroundColor: card,
      shape: const Border(),
      elevation: 0,
    ),
    // 输入框
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark ? McPalette.cardAltDark : McPalette.cardAlt,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(
          color: isDark ? McPalette.deepslateLight : McPalette.stoneDark,
          width: 2,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(
          color: isDark ? McPalette.deepslateLight : McPalette.stoneDark,
          width: 2,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.zero,
        borderSide: BorderSide(
          color: isDark ? McPalette.lavaOrange : McPalette.accent,
          width: 2,
        ),
      ),
    ),
    // 下拉选择
    popupMenuTheme: PopupMenuThemeData(
      color: card,
      shape: const Border(),
      elevation: 0,
      textStyle: bodyFont(size: 13, color: text),
    ),
    dividerTheme: DividerThemeData(
      color: isDark ? McPalette.deepslateLight : McPalette.stone,
      thickness: 1,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: card, border: Border.all(color: Colors.black45, width: 2)),
      textStyle: bodyFont(size: 12, color: text),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: isDark ? McPalette.cardDark : McPalette.dirt,
      contentTextStyle: bodyFont(color: Colors.white, size: 13),
      behavior: SnackBarBehavior.floating,
      shape: const Border.fromBorderSide(BorderSide(color: Colors.black45, width: 2)),
    ),
  );
}
