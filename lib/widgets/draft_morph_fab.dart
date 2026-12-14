import 'package:flutter/material.dart';

/// 「发帖 / 回复」按钮和「草稿」按钮之间的形变切换。
///
/// 两个必须守住的点：
///
/// 1. **组件必须是 [FloatingActionButton]**。它自带 `Hero`（用
///    `_DefaultHeroTag`），从首页点进帖子时按钮要跨页飞行；`Scaffold`
///    还套了一层 `_FloatingActionButtonTransition` 做缩放 + 旋转 + 淡入。
///    早先自己写 Material + InkWell 顶替 FAB，这两套动画全都丢了。
///
/// 2. **两种状态的 FAB 要给不同的 `key`**。`Scaffold` 的过渡是靠
///    `oldWidget.child?.key == widget.child?.key` 判断「是不是换了一个
///    FAB」的，key 一样就当作没换，直接 return，形变自然看不到。
///
/// 时长/曲线沿用框架常量 [kFloatingActionButtonSegue] 与 [Curves.easeIn]，
/// 由外面那层 transition 负责，这里不自己另起动画。
class DraftMorphFab extends StatelessWidget {
  const DraftMorphFab({
    Key? key,
    required this.hasDraft,
    required this.draftIcon,
    required this.draftLabel,
    required this.normalIcon,
    required this.normalLabel,
    required this.isExtended,
    required this.onTap,
    required this.onLongPressDraft,
    this.busy = false,
  }) : super(key: key);

  /// true 时显示草稿条，false 时显示原本的「发帖 / 回复」按钮。
  final bool hasDraft;

  final IconData draftIcon;
  final String draftLabel;
  final IconData normalIcon;
  final String normalLabel;

  /// 普通态是否带文字。发帖是纯图标，回复是「图标 + 回复」。
  final bool isExtended;

  final VoidCallback onTap;
  final VoidCallback onLongPressDraft;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    if (!hasDraft) {
      // 普通态：和原版一字不差。带文字的用扩展版，纯图标的用标准版。
      // key 固定成 normal，草稿态换成 draft，切换时框架才会跑过渡动画。
      return FloatingActionButton(
        key: const ValueKey('fab-normal'),
        onPressed: busy ? null : onTap,
        tooltip: normalLabel,
        isExtended: isExtended,
        child: Icon(busy ? Icons.hourglass_empty : normalIcon),
      );
    }

    // 草稿态：超高条。圆角沿用 M3 FAB 的 16，只把高度和宽度拉长，
    // 颜色仍是 FAB 默认的 primaryContainer / onPrimaryContainer。
    return FloatingActionButton.extended(
      key: const ValueKey('fab-draft'),
      onPressed: busy ? null : onTap,
      icon: Icon(draftIcon),
      // 长按删草稿。FAB 本身没有 onLongPress，只能包一层 GestureDetector；
      // 用 opaque 让整块都能接到长按，单击仍走 FAB 自己的 onPressed
      // （GestureDetector 不声明 onTap，不会抢）。
      label: GestureDetector(
        onLongPress: busy ? null : onLongPressDraft,
        behavior: HitTestBehavior.opaque,
        child: Text(
          draftLabel,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
