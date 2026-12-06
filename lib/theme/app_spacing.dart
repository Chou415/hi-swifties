import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'app_colors.dart';

/// 底部通栏导航的实际占用高度（含系统手势条 / 三键栏安全区）。
/// 页面滚动内容据此留白，避免最后一条被导航条压住。
double bottomNavInset(BuildContext context) {
  final safe = kIsWeb ? 0.0 : MediaQuery.viewPaddingOf(context).bottom;
  final inset = kIsWeb ? 10.0 : (safe > 0 ? safe + 4.0 : 10.0);
  return 54.0 + inset + 10.0;
}

/// Hi, Swifties 间距 / 圆角 / 字号规范
class AppSpacing {
  AppSpacing._();

  // 圆角
  static const double radiusCard = 20; // 卡片圆角
  static const double radiusImage = 12; // 封面 / 图片圆角
  static const double radiusButton = 28; // 按钮全圆角

  // 内边距
  static const double paddingCard = 16; // 卡片内边距
  static const double paddingPage = 16; // 页面左右边距

  // 间距
  static const double gapCard = 12; // 卡片纵向间距
  static const double gapSmall = 8;
  static const double gapMedium = 16;

  // 阴影
  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: AppColors.cardShadow,
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ];

  // 深色模式轻阴影（暗色背景上投影更弱）
  static List<BoxShadow> get darkCardShadow => [
        BoxShadow(
          color: Colors.black.withOpacity(0.3),
          blurRadius: 10,
          offset: const Offset(0, 4),
        ),
      ];
}

class AppTextStyles {
  AppTextStyles._();

  static const String fontFamilyEN = 'Inter';
  static const String fontFamilyZH = 'Source Han Sans';

  // 字号层级
  static const double titleLarge = 24; // 页面大标题
  static const double titleCard = 18; // 卡片标题
  static const double body = 15; // 正文
  static const double caption = 12.5; // 辅助说明

  // 颜色随主题动态取色：build 时读取 Theme.of(context)，不再写死浅色常量。
  static Color _primaryText(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface;
  static Color _secondaryText(BuildContext context) =>
      Theme.of(context).colorScheme.onSurfaceVariant;
  static Color _hintText(BuildContext context) =>
      Theme.of(context).colorScheme.outline;

  static TextStyle titleLargeStyle(BuildContext context) => TextStyle(
        fontSize: titleLarge,
        fontWeight: FontWeight.bold,
        color: _primaryText(context),
        fontFamily: fontFamilyZH,
      );

  static TextStyle titleCardStyle(BuildContext context) => TextStyle(
        fontSize: titleCard,
        fontWeight: FontWeight.w600,
        color: _primaryText(context),
        fontFamily: fontFamilyZH,
      );

  static TextStyle bodyStyle(BuildContext context) => TextStyle(
        fontSize: body,
        color: _secondaryText(context),
        fontFamily: fontFamilyZH,
      );

  static TextStyle captionStyle(BuildContext context) => TextStyle(
        fontSize: caption,
        color: _hintText(context),
        fontFamily: fontFamilyZH,
      );
}
