import 'package:flutter/material.dart';

/// 「这里还存着一份草稿」的浮动按钮。
///
/// 有草稿时**替换**掉原本的「发帖 / 回复」按钮，而不是叠在它上面：
/// 两个按钮挤在右下角会互相遮挡，而且用户这时候十有八九就是想接着
/// 写那份草稿，直接把主入口换成草稿比多按一次更顺手。
///
/// 单击继续编辑，长按删除。不显示内容摘要——摘要信息量很低，还容易
/// 把草稿里的私密内容露在锁屏或截图里。
///
/// 用 [RawMaterialButton] 而不是 [FloatingActionButton]：后者没有
/// `onLongPress`，套一层 GestureDetector 又会把单击一起吞掉。
class DraftBar extends StatelessWidget {
  const DraftBar({
    Key? key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.onLongPress,
  }) : super(key: key);

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      hint: '长按删除草稿',
      child: Material(
        color: scheme.primary,
        elevation: 4,
        borderRadius: BorderRadius.circular(28),
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: scheme.onPrimary),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onPrimary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
