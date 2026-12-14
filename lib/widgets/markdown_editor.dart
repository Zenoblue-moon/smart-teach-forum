import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../core/image_utils.dart';
import '../core/services/forum_service.dart';
import '../core/logger.dart';

/// Markdown 编辑器：带格式化工具栏 + 图片上传。
class MarkdownEditor extends StatefulWidget {
  const MarkdownEditor({
    Key? key,
    required this.controller,
    this.hint = '输入内容…',
    this.minLines = 8,
    this.maxLines = 20,
    this.showToolbar = true,
    this.borderless = false,
  }) : super(key: key);

  final TextEditingController controller;
  final String hint;
  final int minLines;
  final int maxLines;

  /// 是否在输入框上方渲染工具栏。
  ///
  /// 发帖页把工具栏挪到了页面底部固定栏（更接近网页版布局），
  /// 此时这里传 false，避免出现两条工具栏。
  final bool showToolbar;

  /// 去掉输入框边框，用于「标题 / 正文」这类靠留白分区的整页表单。
  final bool borderless;

  @override
  MarkdownEditorState createState() => MarkdownEditorState();
}

/// 公开的 State：发帖页把工具栏放到页面底部时，需要通过它触发插入/上传。
class MarkdownEditorState extends State<MarkdownEditor> {
  bool _uploading = false;

  TextEditingController get _ctrl => widget.controller;

  /// 上传中（供外部显示进度）。
  bool get uploading => _uploading;

  // --- 供外部工具栏调用的公开操作 ---

  void wrapSelection(String prefix, String suffix,
          {String placeholder = '文字'}) =>
      _wrap(prefix, suffix, placeholder: placeholder);

  void insertLinePrefix(String prefix) => _insertLine(prefix);

  Future<void> pickAndUploadImage() => _pickAndUpload();

  Future<void> insertImageUrl() => _insertImageUrl();

  /// 插入链接语法，并把 `https://` 选中，用户直接输入地址即可替换。
  ///
  /// 普通 wrapSelection 会把光标停在整段末尾，插完还得自己挪回括号里，
  /// 这里单独处理一次。
  void insertLink() {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);

    // 选中了文字就把它当链接文字，否则放个占位。
    final label = selected.isEmpty ? '链接文字' : selected;
    const urlPlaceholder = 'https://';
    final replacement = '[$label]($urlPlaceholder)';

    final newText = text.replaceRange(start, end, replacement);
    // 地址在 "[label](" 之后，长度就是 1 + 标签长 + 2。
    final urlStart = start + 1 + label.length + 2;
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection(
        baseOffset: urlStart,
        extentOffset: urlStart + urlPlaceholder.length,
      ),
    );
  }

  /// 插入黑幕（站点 spoiler），只用块级写法。
  ///
  /// 站点支持两种黑幕，这里只做块级：
  /// - 行内 `||文字||`：正则 `/[^\x17]+?/` 排除了段落分隔符，跨行就失效，
  ///   而且散在一行里读起来很碎，不用。
  /// - 块级 `>! 文字`：每行加前缀，末尾 `!<` 收尾，能整段隐藏。
  ///
  /// 有选区时把选中的每一行都加上前缀；没选区就插入一个空模板，
  /// 光标落在内容起始处直接写。
  void insertSpoiler() {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);

    if (selected.isEmpty) {
      const block = '>! 黑幕内容\n!<';
      final newText = text.replaceRange(start, end, block);
      _ctrl.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: start + 3,
          extentOffset: start + 3 + '黑幕内容'.length,
        ),
      );
      return;
    }

    // 选区可能不在行首，先把起始位置回退到行首，整行都纳入处理，
    // 否则前缀会插在半行中间。
    final lineStart = text.lastIndexOf('\n', start - 1) + 1;
    final tail = text.substring(end);
    // 选区结束在行中间时，块结束标记会切断后半行，这里把选区扩到行尾。
    final lineEnd = tail.contains('\n') ? end + tail.indexOf('\n') : text.length;

    final selectedLines = text.substring(lineStart, lineEnd).split('\n');
    final block = '${[
      for (final line in selectedLines) '>! $line',
    ].join('\n')}\n!<';

    final newText = text.replaceRange(lineStart, lineEnd, block);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: lineStart + block.length,
      ),
    );
  }

  void _wrap(String prefix, String suffix, {String placeholder = '文字'}) {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);

    final inner = selected.isEmpty ? placeholder : selected;
    final replacement = '$prefix$inner$suffix';

    final newText = text.replaceRange(start, end, replacement);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: selected.isEmpty ? start + prefix.length : start + replacement.length,
      ),
    );
  }

  void _insertLine(String prefix) {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    // 在行首插入
    final lineStart = text.lastIndexOf('\n', start - 1) + 1;
    final newText = text.replaceRange(lineStart, lineStart, prefix);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + prefix.length),
    );
  }

  Future<void> _pickAndUpload() async {
    if (_uploading) return;
    final picker = ImagePicker();
    XFile? file;
    try {
      file = await picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 80,
      );
    } catch (e, s) {
      AppLogger.instance.swallow('markdown_editor', '_pickAndUpload', e, s);
      file = null;
    }
    if (file == null) return;

    setState(() => _uploading = true);
    try {
      List<int> bytes = await file.readAsBytes();
      String uploadName = file.name;
      if (bytes.length > ImageUtils.maxUploadBytes) {
        bytes = ImageUtils.compress(bytes);
        uploadName = ImageUtils.toJpgName(file.name);
      }
      final url = await ForumService.instance.uploadImage(uploadName, bytes);
      if (!mounted) return;
      _wrap('![图片](', ')', placeholder: url);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('图片已上传并插入')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('图片上传失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _insertImageUrl() async {
    final urlCtrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('插入图片链接'),
        content: TextField(
          controller: urlCtrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'https://…'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, urlCtrl.text.trim()),
            child: const Text('插入'),
          ),
        ],
      ),
    );
    if (result != null && result.isNotEmpty) {
      _wrap('![图片](', ')', placeholder: result);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showToolbar) ...[
          _buildToolbar(),
          const SizedBox(height: 4),
        ],
        TextField(
          controller: _ctrl,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
            hintText: widget.hint,
            border: widget.borderless
                ? InputBorder.none
                : const OutlineInputBorder(),
            contentPadding: widget.borderless
                ? EdgeInsets.zero
                : const EdgeInsets.all(12),
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _toolButton(Icons.format_bold, '粗体', () => _wrap('**', '**')),
          _toolButton(Icons.format_italic, '斜体', () => _wrap('*', '*')),
          _toolButton(Icons.strikethrough_s, '删除线', () => _wrap('~~', '~~')),
          _toolButton(Icons.code, '代码', () => _wrap('`', '`', placeholder: '代码')),
          _toolButton(Icons.format_quote, '引用', () => _insertLine('> ')),
          _toolButton(Icons.link, '链接', () => _wrap('[', '](https://)', placeholder: '文字')),
          _toolButton(Icons.image_outlined, '上传图片', _pickAndUpload),
          _toolButton(Icons.add_link, '图片外链', _insertImageUrl),
          if (_uploading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
        ],
      ),
    );
  }

  Widget _toolButton(IconData icon, String label, VoidCallback onPressed) {
    return Tooltip(
      message: label,
      child: IconButton(
        icon: Icon(icon, size: 20),
        onPressed: onPressed,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}
