import 'package:flutter/material.dart';

// ============ Minecraft 像素风调色板 ============

/// 颜色定义
class TaskColorDef {
  final String name;
  final Color color;
  final Color darkBg;
  const TaskColorDef(this.name, this.color, this.darkBg);
}

/// 任务颜色（4 种），与四象限一一对应固定绑定：
/// 红=I 重要且紧急 / 黄=II 重要不紧急 / 蓝=III 不重要但紧急 / 绿=IV 不重要不紧急
const List<TaskColorDef> kTaskQuadrantColors = [
  TaskColorDef('红色', Color(0xFFCC3322), Color(0xFF7A1F14)),
  TaskColorDef('黄色', Color(0xFFE9C437), Color(0xFF8F7820)),
  TaskColorDef('蓝色', Color(0xFF3D7DD8), Color(0xFF254B85)),
  TaskColorDef('绿色', Color(0xFF5FA83B), Color(0xFF3A6623)),
];

/// 文件夹颜色（7 种，自由选择，仅用于区分文件夹）
const List<TaskColorDef> kTaskColors = [
  TaskColorDef('红色', Color(0xFFCC3322), Color(0xFF7A1F14)),
  TaskColorDef('橙色', Color(0xFFE8871E), Color(0xFF8F5211)),
  TaskColorDef('黄色', Color(0xFFE9C437), Color(0xFF8F7820)),
  TaskColorDef('绿色', Color(0xFF5FA83B), Color(0xFF3A6623)),
  TaskColorDef('蓝色', Color(0xFF3D7DD8), Color(0xFF254B85)),
  TaskColorDef('紫色', Color(0xFF9B59D0), Color(0xFF5E3680)),
  TaskColorDef('灰色', Color(0xFF8A8A8A), Color(0xFF545454)),
];

const List<String> kQuadrantNames = [
  '',
  '重要且紧急',
  '重要不紧急',
  '不重要但紧急',
  '不重要不紧急',
];

const List<String> kQuadrantShort = [
  '',
  'I 重要·紧急',
  'II 重要·不紧急',
  'III 紧急·不重要',
  'IV 不重要·不紧急',
];

/// Minecraft 风格主题色
class McPalette {
  // Light（地上世界：草地/木板/石头）
  static const grass = Color(0xFF7CBD4B);
  static const grassDark = Color(0xFF5E9A38);
  static const dirt = Color(0xFF8B5A2B);
  static const dirtDark = Color(0xFF6B431F);
  static const stone = Color(0xFF9A9A9A);
  static const stoneDark = Color(0xFF757575);
  static const wood = Color(0xFFB8945F);
  static const woodDark = Color(0xFF8A6D42);
  static const sky = Color(0xFF8FC8F8);
  static const bg = Color(0xFFDFE8DC);
  static const card = Color(0xFFF2F0E4);
  static const cardAlt = Color(0xFFE4E2D2);
  static const text = Color(0xFF2B2B2B);
  static const textSub = Color(0xFF5C5C5C);
  static const accent = Color(0xFF3D7DD8); // 蓝宝石
  static const xpGreen = Color(0xFF7FE030);
  static const danger = Color(0xFFCC3322);
  static const gold = Color(0xFFFFAA00);

  // Dark（洞穴：深板岩/黑曜石）
  static const deepslate = Color(0xFF3A3A40);
  static const deepslateLight = Color(0xFF4A4A52);
  static const obsidian = Color(0xFF1B1426);
  static const bgDark = Color(0xFF232329);
  static const cardDark = Color(0xFF33333B);
  static const cardAltDark = Color(0xFF2B2B33);
  static const textDark = Color(0xFFE8E6DC);
  static const textSubDark = Color(0xFFA8A89E);
  static const lavaOrange = Color(0xFFE8871E);
}
