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

  /// 展示用名称（首页缩写用），为空时取板块官方名称。
  final String? label;

  bool get _isAi => tag.isAiTag;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = tag.color != null
        ? colorFromHex(tag.color!, fallback: scheme.primary)
        : scheme.primary;

    final Widget content = _isAi
        ? Icon(
            Icons.smart_toy_outlined,
            size: compact ? 12 : 15,
            color: selected ? AppTokens.on(color) : color,
          )
        : Text(
            label ?? tag.name,
            style: TextStyle(
              color: selected ? AppTokens.on(color) : color,
              fontSize: compact ? 11 : 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            ),
          );

    final chip = Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? (_isAi ? 6 : 9) : (_isAi ? 8 : 12),
        vertical: compact ? 4 : 6,
      ),
      decoration: BoxDecoration(
        color: selected ? color : AppTokens.soft(color, 0.12),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        border: Border.all(
          color: selected ? color : AppTokens.soft(color, 0.3),
          width: 0.8,
        ),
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
