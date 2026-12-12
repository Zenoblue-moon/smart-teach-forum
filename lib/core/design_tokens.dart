import 'package:flutter/material.dart';

/// 设计系统 Token —— 对应界面优化提案中的设计语言。
///
/// 所有组件从这里取值，保证 6 套主题预设 + 深浅色下视觉一致。
/// 品牌主色仍由 ColorScheme.primary 提供（随主题预设/动态取色变化），
/// 这里只放「不随主题变化的语义色」与「尺度 token」。
class AppTokens {
  const AppTokens._();

  /// 衬线标题字体族（与提案 Noto Serif SC 对应，按平台回退）。
  static const String serifFont = 'Noto Serif SC';

  /// 圆角尺度。
  static const double radiusSm = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusPill = 100;

  /// 间距尺度（4pt 基准）。
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 24;

  /// 语义色：状态标签、通知等使用，跨主题保持稳定识别。
  static const Color solved = Color(0xFF26A03D); // 已解决 · 智教绿
  static const Color sticky = Color(0xFFE53935); // 置顶 · 热红
  static const Color tagSticky = Color(0xFFFB8C00); // 板块置顶 · 橙
  static const Color locked = Color(0xFF757575); // 锁定 · 中性灰
  static const Color info = Color(0xFF1068AF); // 信息 · 海洋蓝
  static const Color orange = Color(0xFFFB8C00); // 等级/点缀橙

  /// 板块卡片调色板（与提案的六色网格对应）。
  static const List<Color> tagColors = [
    Color(0xFF26A03D),
    Color(0xFF1068AF),
    Color(0xFFFB8C00),
    Color(0xFF8E24AA),
    Color(0xFF00ACC1),
    Color(0xFFE53935),
  ];

  /// 根据索引取一个稳定的板块卡片色。
  static Color tagColor(int index) =>
      tagColors[index % tagColors.length];

  /// 语义背景：在深色/浅色下都保持可读的低透明度底色。
  static Color soft(Color color, [double opacity = 0.12]) =>
      color.withOpacity(opacity);

  /// 依据颜色亮度返回可读的前景色。
  static Color on(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? Colors.white
          : Colors.black;
}
