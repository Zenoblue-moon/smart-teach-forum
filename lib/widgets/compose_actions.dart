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
            width: 13,
            height: 13,
            child: CircularProgressIndicator(strokeWidth: 2, color: fg),
          )
        : icon != null
            ? Icon(icon, size: 15, color: fg)
            : Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.1,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              );

    return SizedBox(
      height: height,
      child: Material(
        color: bg,
        borderRadius: radius,
        child: InkWell(
          onTap: busy ? null : onPressed,
          borderRadius: radius,
          child: Padding(
            // 有图标时左右留白收紧，避免胶囊过宽。
            padding: EdgeInsets.symmetric(horizontal: icon != null ? 8 : 12),
            child: Center(child: child),
          ),
        ),
      ),
    );
  }
}
