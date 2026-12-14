import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// 正文的选择工具栏：在系统「复制 / 全选」之外加一个「引用」。
///
/// Flutter 3.0.5 的 `SelectableText` 还没有 `contextMenuBuilder`，只能通过
/// `selectionControls` 整个替换工具栏。这里自己搭一个横向胶囊，行为和系统
/// 工具栏一致（贴近选区中点显示），额外多一个「引用」入口。
class QuoteSelectionControls extends MaterialTextSelectionControls {
  QuoteSelectionControls({required this.onQuote});

  /// 点「引用」时把选中文字交给外层。为空表示不提供引用。
  final void Function(String selected) onQuote;

  @override
  Widget buildToolbar(
    BuildContext context,
    Rect globalEditableRegion,
    double textLineHeight,
    Offset selectionMidpoint,
    List<TextSelectionPoint> endpoints,
    TextSelectionDelegate delegate,
    ClipboardStatusNotifier? clipboardStatus,
    Offset? lastSecondaryTapDownPosition,
  ) {
    final selected = delegate.textEditingValue.selection.textInside(
          delegate.textEditingValue.text,
        );
    if (selected.trim().isEmpty) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 贴着选区上方显示：工具栏自身高约 34（9 + 16 + 9），再留 6px 间隙。
    // 关键是只减「高度 + 小间隙」，减太多会飘到离选区很远的地方。
    const toolbarHeight = 34.0;
    const gap = 6.0;
    return Stack(
      children: [
        Positioned(
          left: selectionMidpoint.dx.clamp(8.0, double.infinity),
          top: (selectionMidpoint.dy - textLineHeight - toolbarHeight - gap)
              .clamp(0.0, double.infinity),
          child: Material(
            elevation: 3,
            borderRadius: BorderRadius.circular(10),
            color: isDark ? const Color(0xFF2A2E2A) : Colors.white,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _button(
                  context,
                  icon: Icons.copy_rounded,
                  label: '复制',
                  color: scheme.onSurface,
                  onTap: () => delegate.copySelection(SelectionChangedCause.toolbar),
                ),
                _button(
                  context,
                  icon: Icons.format_quote_rounded,
                  label: '引用',
                  color: scheme.primary,
                  onTap: () {
                    delegate.hideToolbar();
                    onQuote(selected.trim());
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _button(
    BuildContext context, {
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
