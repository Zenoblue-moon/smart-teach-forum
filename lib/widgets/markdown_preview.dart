import 'package:flutter/material.dart';

import '../core/utils.dart';
import 'html_content.dart';

/// 回复/发帖时的实时预览：把输入框里的 Markdown 实时渲染成正文样式，
/// 放在输入框下方，编辑过程中即时看到发布后的样子。
class MarkdownPreview extends StatefulWidget {
  const MarkdownPreview({Key? key, required this.controller})
      : super(key: key);

  final TextEditingController controller;

  @override
  State<MarkdownPreview> createState() => _MarkdownPreviewState();
}

class _MarkdownPreviewState extends State<MarkdownPreview> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant MarkdownPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onChanged);
      widget.controller.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final text = widget.controller.text;
    if (text.trim().isEmpty) return const SizedBox.shrink();

    final html = markdownToHtml(text);
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        // 不用描边：靠一层很淡的底色把预览和正文区分开就够了，
        // 描边在小屏上显得很重。深色主题用白色低透明度，浅色用黑色。
        color: scheme.brightness == Brightness.dark
            ? Colors.white.withOpacity(0.04)
            : Colors.black.withOpacity(0.03),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.visibility_outlined,
                  size: 15, color: scheme.onSurfaceVariant),
              const SizedBox(width: 5),
              Text(
                '预览',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 复用帖子正文渲染组件：预览效果与发布后一致（图片、代码、引用）。
          HtmlContent(html: html),
        ],
      ),
    );
  }
}
