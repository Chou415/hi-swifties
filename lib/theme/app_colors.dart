import 'package:flutter/material.dart';

/// Hi, Swifties 配色规范
/// 背景：红橙 → 蜜桃粉 → 薰衣草紫柔化水彩渐变；主交互色为柔暖粉。
class AppColors {
  AppColors._();

  // —— 主交互色（柔暖粉，替代浓珊瑚红）——
  static const Color primary = Color(0xFFE5636E); // 主按钮 / 选中态
  static const Color primarySoft = Color(0xFFF7B8BE); // 标签胶囊 / 次级按钮描边
  static const Color primaryLight = Color(0xFFFDE3E5); // 浅粉底

  // —— 辅助点缀 ——
  static const Color accentPurple = Color(0xFFB565D8); // 收藏 / 选中小图标
  static const Color gold = Color(0xFFD4A373); // 二十周年徽章 / 限量标签

  // —— 背景与卡片 ——
  static const Color pageBg = Color(0xFFFDF6F7); // 暖奶白页面底色
  static const Color cardBg = Color(0xFFFFFFFF); // 卡片纯白

  /// 深色模式下这些底色要跟着主题走，页面里别再写死白色
  static Color card(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkCard : cardBg;

  static Color sheet(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? darkCard : Colors.white;

  static Color page(BuildContext context) => Theme.of(context).scaffoldBackgroundColor;
  static const Color cardShadow = Color(0x1AF2C2C7); // 浅粉阴影（低透明度）

  // —— 文字层级 ——
  static const Color textPrimary = Color(0xFF2B2128); // 近黑主标题 / 正文
  static const Color textSecondary = Color(0xFF5C4E54); // 正文偏深
  static const Color textHint = Color(0xFF7D6B72); // 辅助说明暖灰

  // —— 中性线条 ——
  static const Color divider = Color(0x1A7D6B72);

  // —— 背景渐变（对应参考图红橙 → 粉紫）——
  static const List<Color> backgroundGradient = [
    Color(0xFFE63946), // 上：珊瑚红
    Color(0xFFFF8C69), // 暖橙
    Color(0xFFFFB5A7), // 蜜桃粉
    Color(0xFFF4A6C6), // 樱花粉
    Color(0xFFB565D8), // 下：薰衣草紫
  ];

  // —— 深色模式预留 ——
  static const Color darkBg = Color(0xFF2A1822);
  static const Color darkCard = Color(0xFF3A2430);
  static const Color darkTextPrimary = Color(0xFFF8EDEF);
  static const Color darkTextSecondary = Color(0xFFC9B4BC);
  static const Color darkTextHint = Color(0xFF9C878F);
  static const Color darkPrimaryLight = Color(0xFF4A2E38);
}
