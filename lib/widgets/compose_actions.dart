import 'package:flutter/material.dart';

/// 发帖页与回复页顶栏那组小按钮：预览切换、删除草稿、提交。
///
/// 三个按钮统一高度与圆角，避免各自拼一套 `styleFrom` 导致粗细不一。
class ComposeBarButton extends StatelessWidget {
  const ComposeBarButton({
    Key? key,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.filled = false,
    this.danger = false,
    this.icon,
  }) : super(key: key);

  /// 按钮文字。`busy` 为真时换成转圈，文字不显示。
  final String label;

  /// 为 null 时按钮禁用。
  final VoidCallback? onPressed;

  /// 提交中：显示转圈并禁用点击。
  final bool busy;

  /// 实心（提交按钮）还是淡底（预览等次要按钮）。
  final bool filled;

  /// 危险操作：文字用错误色。
  final bool danger;

  /// 可选的左侧图标。传了就不再显示文字，用于纯图标按钮。
  final IconData? icon;

  /// 统一高度。顶栏按钮只做辅助动作，压到 26 才不显得笨重。
  ///
  /// 上一版只收了宽度、高度仍是 30，按钮看起来还是偏厚；这里把高度
  /// 作为主要尺寸来收，宽度靠左右内边距自然跟随。
  static const double height = 26;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final Color fg;
    if (danger) {
      fg = scheme.error;
    } else if (filled) {
      fg = scheme.onPrimary;
    } else {
      fg = scheme.primary;
    }

    // 淡底色用同色系低透明度，浅色主题下是一个很轻的色块，
    // 不描边也能和顶栏背景区分开。
    final Color bg = filled
        ? scheme.primary
        : (danger
            ? scheme.error.withOpacity(0.10)
            : scheme.primary.withOpacity(0.10));

    final radius = BorderRadius.circular(height / 2);

    final child = busy
        ? SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        : icon != null
            ? Icon(icon, size: 16, color: fg)
            : Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              );

    // 注意：AppBar 的 actions 是 CrossAxisAlignment.stretch 的 Row，
    // 子项会被强制拉满工具栏高度（56），光写 SizedBox(height:) 不生效——
    // 高度一直没变、只有内边距在变，就是这么来的。
    // 这里用 Center 把自身从拉伸中解放出来，height 才真正起作用。
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: SizedBox(
        height: height,
        child: Material(
          color: bg,
          borderRadius: radius,
          child: InkWell(
            onTap: busy ? null : onPressed,
            borderRadius: radius,
            child: Padding(
              // 宽度回到原来的留白，只收高度。
              padding: EdgeInsets.symmetric(horizontal: icon != null ? 10 : 14),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
  }
}
