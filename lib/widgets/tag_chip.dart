import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../core/models.dart';
import '../core/utils.dart';

/// 板块 / 标签胶囊。
///
/// 提案样式：柔和底色的胶囊，选中态填充主色，语义色来自标签自身颜色。
class TagChip extends StatelessWidget {
  const TagChip({
    Key? key,
    required this.tag,
    this.selected = false,
    this.onTap,
    this.compact = false,
    this.label,
  }) : super(key: key);

  final Tag tag;
  final bool selected;
  final VoidCallback? onTap;

  /// 紧凑模式：用于讨论卡片顶部成组展示。
  final bool compact;

  /// 展示用名称，为空时取板块官方名称。
  final String? label;

  bool get _isAi => tag.isAiTag;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = tag.color != null
        ? colorFromHex(tag.color!, fallback: scheme.primary)
        : scheme.primary;

    // 板块色来自论坛配置，深浅不一（墨绿、浅粉都有）。胶囊底色是主色
    // 12~20% 叠在卡片上，文字若直接用原色，深色主题里会糊成一片，
    // 所以按实际底色算一遍对比度再定前景色。
    final cardBg = Theme.of(context).cardTheme.color ??
        Theme.of(context).scaffoldBackgroundColor;
    final chipBg = Color.alphaBlend(
      AppTokens.soft(color, isDark ? 0.20 : 0.12),
      cardBg,
    );
    final fg =
        selected ? AppTokens.on(color) : AppTokens.readableOn(color, chipBg);

    // AI 胶囊只有图标没有文字。文字胶囊的高度是「行高 + 上下内边距」，
    // 而单个 Icon 的高度就等于图标本身，短一截；并排时两者垂直居中，
    // 图标看起来就偏上或偏下、和旁边胶囊不齐。
    //
    // 这里给图标一个和文字行等高的方块，再用 Center 把图标摆在中间，
    // 两种胶囊的高度就由同一套数值得出。
    final double labelFontSize = compact ? 11 : 13;
    final double labelLineHeight = labelFontSize * 1.25;
    final Widget content = _isAi
        ? SizedBox(
            width: compact ? 12 : 15,
            height: labelLineHeight,
            child: Center(
              child: Icon(
                Icons.smart_toy_outlined,
                size: compact ? 12 : 15,
                color: fg,
              ),
            ),
          )
        : Text(
            label ?? tag.name,
            // 卡片底部那一行宽度有限（作者 + 板块 + 数据都在里面），
            // 宽度不够时省略号收尾，至少别把行撑破。
            maxLines: 1,
            // 不能关 softWrap。关掉之后 Text 会按「单行无限宽」排版，
            // 父级给的宽度上限对它不起作用，于是明明还有空间却提前
            // 收成省略号——卡片底部那个子版胶囊右侧留一大块空就是这
            // 么来的。配合 maxLines 1，softWrap 开着才能真正吃满可用
            // 宽度再截断。
            softWrap: true,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: labelFontSize,
              // 钉死行高，避免不同字体回退时行高变化导致胶囊忽高忽低。
              height: 1.25,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          );

    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? (_isAi ? 6 : 9) : (_isAi ? 8 : 12),
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: selected ? color : AppTokens.soft(color, isDark ? 0.20 : 0.12),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        // 不再描边：细边在浅色底上会显脏，胶囊靠底色区分就够了。
      ),
      child: content,
    );

    if (onTap == null) return chip;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      child: chip,
    );
  }
}
