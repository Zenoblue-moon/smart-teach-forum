import 'package:flutter/material.dart';

import '../core/design_tokens.dart';

/// 板块标签胶囊。
///
/// 正文里的 `[#板块]`（TagMention）和板块页的子版格子共用这一套渲染，
/// 保证「同一个标签在哪里看到都是同一个样子」。
class TagMentionChip extends StatelessWidget {
  const TagMentionChip({
    Key? key,
    required this.name,
    required this.icon,
    required this.color,
    this.onTap,
    this.padding = const EdgeInsets.only(right: 5, bottom: 3),
    this.dense = true,
  }) : super(key: key);

  final String name;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  /// 外层留白。正文里是多枚胶囊连着排，靠右、下留白隔开；
  /// 板块页由 Wrap 的 spacing 负责，传 zero 即可。
  final EdgeInsets padding;

  /// 紧凑尺寸。正文行内跟着字号走，用紧凑档；
  /// 板块页是独立的信息单元，放大一档更好点。
  final bool dense;

  // 两档尺寸：正文行内要跟着正文行高，板块页可以大一些。
  double get _font => dense ? 11.5 : 13;
  double get _dot => dense ? 18 : 21;
  double get _iconSize => dense ? 10.5 : 12;
  double get _gap => dense ? 5 : 6;
  EdgeInsets get _inner => dense
      ? const EdgeInsets.fromLTRB(3, 3, 9, 3)
      : const EdgeInsets.fromLTRB(4, 4, 11, 4);

  // 正文行内必须单行（跟着段落走，两行会把行高顶开）；
  // 板块页是独立单元，长名字（InkCanvasForClass Community Edition）
  // 折成两行比截成省略号更好认。
  int get _maxLines => dense ? 1 : 2;

  @override
  Widget build(BuildContext context) {
    // 官网部分主色很浅（#feb4b4）或很近黑（#0b4c18）：浅色主题压暗、
    // 深色主题提亮，统一按「12~18% 主色叠在正文背景上」的实际底色算对比度。
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chipBg = Color.alphaBlend(
      color.withOpacity(isDark ? 0.18 : 0.12),
      Theme.of(context).scaffoldBackgroundColor,
    );
    final textColor = AppTokens.readableOn(color, chipBg);
    final onDot = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;

    final chip = Padding(
      padding: padding,
      child: Container(
        padding: _inner,
        decoration: BoxDecoration(
          color: color.withOpacity(isDark ? 0.18 : 0.12),
          borderRadius: BorderRadius.circular(999),
          // 去掉细描边，靠底色区分即可。
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          // 图标和文字一律按中线对齐。
          //
          // 以前非紧凑档用的是 start：图标容器 21×21，文字行高只有
          // 13×1.15≈15，顶部一对齐，文字就贴在胶囊上半部，图标下沿
          // 悬在文字底下 6px——看起来就是「板块页胶囊的字没居中」。
          // 折成两行时图标居中略低于首行，比顶着上沿更好看。
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: _dot,
              height: _dot,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(icon, size: _iconSize, color: onDot),
            ),
            SizedBox(width: _gap),
            Flexible(
              child: Text(
                name,
                maxLines: _maxLines,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: _font,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return chip;
    // 用 GestureDetector 而非 InkWell：胶囊可能挂在 WidgetSpan 里，没有
    // Material 祖先，水波纹画不出来，反而会把点击区域吃掉。
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: chip,
    );
  }
}
