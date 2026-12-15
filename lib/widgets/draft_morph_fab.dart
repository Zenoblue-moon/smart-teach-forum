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
    final scheme = Theme.of(context).colorScheme;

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

    // 草稿态：按钮本体里「草稿名 + 长按删除」上下两行。
    //
    // 两点容易踩：
    // 1. key 必须挂在**最外层**。`Scaffold` 判断「换没换 FAB」看的是
    //    `widget.child?.key`，挂在里面那颗 FAB 上等于没换，过渡不跑。
    // 2. 长按不能用一个 `HitTestBehavior.opaque` 的 GestureDetector 罩在
    //    最外面——它会把命中测试整块吃掉，里面 FAB 的 `onPressed` 就再也
    //    收不到点击，按钮直接点不动。改成 `deferToChild`，只有子组件
    //    自己命中时才响应，点击照常落进 FAB。
    return GestureDetector(
      key: const ValueKey('fab-draft'),
      onLongPress: busy ? null : onLongPressDraft,
      behavior: HitTestBehavior.deferToChild,
      child: FloatingActionButton.extended(
        onPressed: busy ? null : onTap,
        // 圆角沿用 M3 FAB 的 16，颜色仍是 FAB 默认的
        // primaryContainer / onPrimaryContainer。
        icon: Icon(draftIcon),
        // 提示放进按钮内部，跟着按钮一起走。
        // FAB 的高度由内容撑开，两行文字不会溢出。
        label: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              draftLabel,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '长按删除',
              style: TextStyle(
                fontSize: 10,
                height: 1.1,
                // FAB 前景色是 onPrimaryContainer，这里降一点透明度，
                // 不另取一个颜色，深色浅色都不用单独调。
                color: scheme.onPrimaryContainer.withOpacity(0.62),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
