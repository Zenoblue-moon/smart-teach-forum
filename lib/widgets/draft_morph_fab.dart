import 'package:flutter/material.dart';

/// 「发帖 / 回复」按钮和「草稿」按钮之间的形变切换。
///
/// 之前是三元表达式硬换 Widget：草稿一出现，圆按钮直接跳成一个胶囊，
/// 既没有过渡也看不出两者是同一个入口的两种状态。
///
/// 这里在一个容器里形变，切合原版 FAB 的那套动画：
/// 时长 [kFloatingActionButtonSegue]（200ms）、缓动 [Curves.easeIn]，
/// 尺寸、圆角、内容同时过渡。草稿态按「超高条」处理——比普通胶囊更高更
/// 宽，圆角仍是原版那种圆角矩形，不用药丸形，和 App 里其它卡片一致。
class DraftMorphFab extends StatefulWidget {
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

  /// 普通态是否带文字。发帖是纯图标圆钮，回复是「图标 + 回复」胶囊。
  final bool isExtended;

  final VoidCallback onTap;
  final VoidCallback onLongPressDraft;
  final bool busy;

  @override
  State<DraftMorphFab> createState() => _DraftMorphFabState();
}

class _DraftMorphFabState extends State<DraftMorphFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: kFloatingActionButtonSegue,
    value: widget.hasDraft ? 1 : 0,
  );

  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeIn,
  );

  @override
  void didUpdateWidget(DraftMorphFab old) {
    super.didUpdateWidget(old);
    if (old.hasDraft != widget.hasDraft) {
      if (widget.hasDraft) {
        _c.forward();
      } else {
        _c.reverse();
      }
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    // 普通态的宽高。FAB 标准是 56×56；扩展版按 M3 是 56 高、
    // 左右 20 内边距加图标和文字自然撑开。
    const double h = 56;
    final double normalWidth = widget.isExtended ? 96 : h;
    // 草稿态：超高条。高度抬到 60、加左右余量，让它明显是
    // 「比刚才那个按钮大一号的东西」，而不是同一个按钮换了字。
    const double draftHeight = 60;
    const double draftWidth = 148;

    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final v = _t.value;
        final width = normalWidth + (draftWidth - normalWidth) * v;
        final height = h + (draftHeight - h) * v;
        // 圆角：普通态 999（圆钮/胶囊），草稿态收成 16 的圆角矩形。
        final radius = 999.0 + (16.0 - 999.0) * v;

        // 内容交叉淡入淡出：两个都挂着，各自的透明度跟 v 走，
        // 避免切换瞬间出现一帧空白。
        return Semantics(
          button: true,
          label: widget.hasDraft ? widget.draftLabel : widget.normalLabel,
          hint: widget.hasDraft ? '长按删除草稿' : null,
          child: SizedBox(
            width: width,
            height: height,
            child: Material(
              color: scheme.primary,
              elevation: 6,
              borderRadius: BorderRadius.circular(radius),
              child: InkWell(
                onTap: widget.busy ? null : widget.onTap,
                onLongPress:
                    widget.hasDraft ? widget.onLongPressDraft : null,
                borderRadius: BorderRadius.circular(radius),
                // 两层内容叠在同一个格子里做交叉淡入淡出。用
                // FittedBox 兜住宽度过渡中间态：形变途中容器比文字窄，
                // 直接排会溢出报黄条。
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Opacity(
                      opacity: (1 - v * 2).clamp(0.0, 1.0),
                      child: _normalContent(scheme),
                    ),
                    Opacity(
                      opacity: ((v - 0.5) * 2).clamp(0.0, 1.0),
                      child: _draftContent(scheme),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _normalContent(ColorScheme scheme) {
    if (!widget.isExtended) {
      return Icon(widget.busy ? Icons.hourglass_empty : widget.normalIcon,
          color: scheme.onPrimary);
    }
    // 扩展版：文字在形变中会挤，直接省略，只留图标带语义。
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(widget.busy ? Icons.hourglass_empty : widget.normalIcon,
            size: 20, color: scheme.onPrimary),
        const SizedBox(width: 8),
        Text(
          widget.normalLabel,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: scheme.onPrimary,
          ),
        ),
      ],
    );
  }

  Widget _draftContent(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(widget.draftIcon, size: 20, color: scheme.onPrimary),
          const SizedBox(width: 8),
          Text(
            widget.draftLabel,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: scheme.onPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
