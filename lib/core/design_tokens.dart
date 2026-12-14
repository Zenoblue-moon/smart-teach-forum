import 'package:flutter/material.dart';

/// 设计系统 Token —— 对应界面优化提案中的设计语言。
///
/// 所有组件从这里取值，保证 6 套主题预设 + 深浅色下视觉一致。
/// 品牌主色仍由 ColorScheme.primary 提供（随主题预设/动态取色变化），
/// 这里只放「不随主题变化的语义色」与「尺度 token」。
class AppTokens {
  const AppTokens._();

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
  // 三种置顶是三层层级，颜色必须各不相同，否则列表里分不出谁更高：
  // 超级置顶（全站）最重，用洋红；普通置顶用热红；板块置顶用橙。
  static const Color stickiest = Color(0xFFD81B60); // 超级置顶 · 洋红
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
  static Color tagColor(int index) => tagColors[index % tagColors.length];

  /// 语义背景：在深色/浅色下都保持可读的低透明度底色。
  static Color soft(Color color, [double opacity = 0.12]) =>
      color.withOpacity(opacity);

  /// 依据颜色亮度返回可读的前景色。
  static Color on(Color color) =>
      ThemeData.estimateBrightnessForColor(color) == Brightness.dark
          ? Colors.white
          : Colors.black;

  /// WCAG 相对亮度（0 = 纯黑，1 = 纯白）。
  static double luminance(Color c) {
    double lin(int v) {
      final s = v / 255;
      return s <= 0.03928
          ? s / 12.92
          : ((s + 0.055) / 1.055) *
              ((s + 0.055) / 1.055) *
              ((s + 0.055) / 1.055);
    }

    return 0.2126 * lin(c.red) + 0.7152 * lin(c.green) + 0.0722 * lin(c.blue);
  }

  /// 两色对比度（1 ~ 21），WCAG 正文要求 ≥ 4.5。
  static double contrast(Color a, Color b) {
    final la = luminance(a);
    final lb = luminance(b);
    final hi = la > lb ? la : lb;
    final lo = la > lb ? lb : la;
    return (hi + 0.05) / (lo + 0.05);
  }

  /// 把 [color] 调到在 [background] 上读得清（对比度 ≥ [target]）。
  ///
  /// 深色底往白里提、浅色底往黑里压，保持原色相；板块色来自论坛配置，
  /// 有近黑的墨绿、也有很浅的粉，直接拿来当文字色会在深色主题里糊成一片。
  static Color readableOn(Color color, Color background,
      {double target = 4.5}) {
    if (contrast(color, background) >= target) return color;
    final towards = luminance(background) < 0.5 ? Colors.white : Colors.black;
    var out = color;
    for (var i = 0; i < 30; i++) {
      out = Color.lerp(out, towards, 0.06)!;
      if (contrast(out, background) >= target) return out;
    }
    return towards;
  }
}
