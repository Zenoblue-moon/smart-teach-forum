import 'package:flutter/widgets.dart';

/// 让 `NestedScrollView` 的头部只在**最顶部**才响应下拉展开。
///
/// 默认行为：内层列表滑到顶后继续下拉，多余的滚动量会转给外层，
/// 头部（`SliverAppBar`）于是重新铺开。结果是在页面任何位置往下滑一下，
/// 大封面就弹回来，很打断阅读。
///
/// 这里在外层滚动位置上拦截：只要外层还没回到 `pixels == 0`（即头部仍
/// 处于收起状态），就不允许它往正方向走，下拉动作被吞掉。等用户真的滑
/// 到最顶端，外层 `pixels` 归零，才恢复正常手感。
class CollapseOnlyAtTopPhysics extends ClampingScrollPhysics {
  const CollapseOnlyAtTopPhysics({ScrollPhysics? parent})
      : super(parent: parent);

  @override
  CollapseOnlyAtTopPhysics applyTo(ScrollPhysics? ancestor) {
    return CollapseOnlyAtTopPhysics(parent: buildParent(ancestor));
  }

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    // 松手后的惯性同样不能把头部带回展开状态。
    if (velocity > 0 && position.pixels > position.minScrollExtent) {
      return null;
    }
    return super.createBallisticSimulation(position, velocity);
  }

  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) {
    // value 是目标位置，比当前小表示向上（内容上滑、头部收起），
    // 比当前大表示向下（头部要展开）。
    final expanding = value < position.pixels;
    if (!expanding) {
      return super.applyBoundaryConditions(position, value);
    }

    // 只有本来就贴在顶部时才允许展开；否则把向下的位移全部吃掉。
    if (position.pixels <= position.minScrollExtent) {
      return super.applyBoundaryConditions(position, value);
    }
    return value - position.pixels;
  }
}
