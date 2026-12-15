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

  /// 最多显示几行。传 null 表示随内容无限增高，由外层滚动容器负责滚动。
  ///
  /// 发帖页把标题和正文并进同一个滚动区后就是这种用法：编辑器自己不能再
  /// 滚，否则会出现「里外两层滚动」，滑一下只动正文、标题不动。
  final int? maxLines;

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

  /// 输入框焦点由这里持有，而不是交给 TextField 自己建。
  ///
  /// 回复页要让「点整页任意位置都能开始打字」，外部需要能把焦点交给
  /// 输入框，所以必须有一个能拿到手的 FocusNode。
  final FocusNode _focusNode = FocusNode();

  TextEditingController get _ctrl => widget.controller;

  /// 上传中（供外部显示进度）。
  bool get uploading => _uploading;

  /// 把焦点交给输入框（点空白处开始打字用）。
  void focus() => _focusNode.requestFocus();

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  // --- 供外部工具栏调用的公开操作 ---

  void wrapSelection(String prefix, String suffix,
          {String placeholder = '文字'}) =>
      _wrap(prefix, suffix, placeholder: placeholder);

  void insertLinePrefix(String prefix) => _insertLine(prefix);

  /// 在光标处插入一段文字（`@` 提及用）。
  ///
  /// 和 [insertLinePrefix] 不同：那个跳到行首，对标题、列表这类块级语法
  /// 是对的，但 `@` 是行内标记——在段落中间点提及却跑到行首去，位置就
  /// 错了。这里改为：有选区就插在选区之前（不覆盖用户选中的文字），
  /// 没选区就插在光标处。
  void insertAtCursor(String text) {
    final full = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : full.length;
    final newText = full.replaceRange(start, start, text);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  /// 块级前缀：给选中的每一行都加前缀（引用、无序列表、有序列表用）。
  ///
  /// 和 [insertLinePrefix] 的区别：那个只管光标所在的第一行，选区跨多行
  /// 时也只加一道前缀。工具栏上这几个按钮本来该按整块处理，之前错接了
  /// 单行版本，选中多行再点列表 / 引用就只动第一行，看着像「点了没反应」。
  void insertBlockPrefix(String prefix, {bool numbered = false}) =>
      _insertBlock(prefix, numbered: numbered);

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

  /// 插入黑幕（站点 spoiler）。
  ///
  /// 每一行都自成一对 `>!` … `!<`，多行就是多对：
  ///
  /// ```
  /// >!第一行!<
  /// >!第二行!<
  /// ```
  ///
  /// 这是站点官方认的写法。之前写成「每行加 `>!` 前缀、`!<` 只在整块末尾
  /// 出现一次」，本地预览能靠容错兜住，但服务端渲染时第二行之后就不算
  /// 黑幕了。
  ///
  /// 有选区时把选中的每一行都包成一对；没选区就插入占位内容，
  /// 光标落在占位文字上，直接打字覆盖。
  void insertSpoiler() {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);

    // 前后标记都要写全：`>!` 是开头，`!<` 是结尾，和站点工具栏的
    // {prefix: ">!", suffix: "!<"} 一致。少写 `!<` 时，本地预览能靠自愈
    // 兜住，但提交到服务器后未必能被正确识别，所以不能省。
    //
    // 不写空格、不额外换行，单行就是紧贴的 `>!文字!<`。
    if (selected.isEmpty) {
      const placeholder = '黑幕内容';
      const prefix = '>!';
      const suffix = '!<';
      final block = '$prefix$placeholder$suffix';
      final newText = text.replaceRange(start, end, block);
      _ctrl.value = TextEditingValue(
        text: newText,
        selection: TextSelection(
          baseOffset: start + prefix.length,
          extentOffset: start + prefix.length + placeholder.length,
        ),
      );
      return;
    }

    // 每行各自成对。保持行数不变，空行原样传下去（空行也包一对会变成
    // 空的 `>!!<`，反而制造出奇怪的黑幕块）。
    final body = selected
        .split('\n')
        .map((l) => l.trim().isEmpty ? l : '>!$l!<')
        .join('\n');

    final newText = text.replaceRange(start, end, body);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: start + body.length,
      ),
    );
  }

  void _wrap(String prefix, String suffix, {String placeholder = '文字'}) {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final selected = text.substring(start, end);

    // 选中多行时要每行各自成对，不能整块只在首尾套一对标记。
    //
    // `**a\nb\nc**` 这种写法在 Markdown 里不成立：行内标记不跨行，
    // 服务端只会把首行的 `**a` 和末行的 `c**` 认成标记，中间几行
    // 原样输出——用户看到的就是「只在首行和尾行加了东西」。
    //
    // 空行保持原样（空行也包一对会变成 `****`，反而制造垃圾）。
    final lines = selected.split('\n');
    final isMultiline = lines.length > 1;
    final replacement = selected.isEmpty
        ? '$prefix$placeholder$suffix'
        : isMultiline
            ? lines
                .map((l) => l.trim().isEmpty ? l : '$prefix$l$suffix')
                .join('\n')
            : '$prefix$selected$suffix';

    final newText = text.replaceRange(start, end, replacement);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: selected.isEmpty
            ? start + prefix.length
            : start + replacement.length,
      ),
    );
  }

  /// 在行首插入单行前缀（标题 `### ` 这类）。
  void _insertLine(String prefix) {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : start;

    // 选区扩到整行：从行中间点标题时，只给光标所在行加前缀即可。
    final lineStart = text.lastIndexOf('\n', start - 1) + 1;
    final newlineAt = text.indexOf('\n', end);
    final lineEnd = newlineAt == -1 ? text.length : newlineAt;

    final block = text.substring(lineStart, lineEnd);
    // 行首已有的 `#` 标记先剥掉，否则重复点会叠成 `# # # 标题`，
    // 换级别（`#` → `##`）时也没法替换。
    final headingRe = RegExp(r'^\s*#{1,6}\s+');
    final stripped = block.replaceFirst(headingRe, '');
    final newText = text.replaceRange(lineStart, lineEnd, '$prefix$stripped');
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: lineStart + prefix.length + stripped.length,
      ),
    );
  }

  /// 块级前缀：给选中的每一行都加前缀，并在整块前后各补一个空行。
  ///
  /// 对齐站点工具栏的 `multiline` + `surroundWithNewlines`：引用、无序列表、
  /// 有序列表都走这套。前后留空行是必须的——Markdown 里块级语法紧贴上一段
  /// 文字时，会被当成上一段的续行，渲染不出列表或引用块。
  void _insertBlock(String prefix, {bool numbered = false}) {
    final text = _ctrl.text;
    final sel = _ctrl.selection;
    var start = sel.isValid ? sel.start : text.length;
    var end = sel.isValid ? sel.end : text.length;

    // 选区先扩到整行：从行中间拖到行中间时，直接把选区首尾那一行
    // 拦腰截断会拼出「aa\n- a」这种半截内容，用户看到的就是「点了没反应」。
    while (start > 0 && text[start - 1] != '\n') {
      start--;
    }
    while (end < text.length && text[end] != '\n') {
      end++;
    }
    final selected = text.substring(start, end);

    // 选区按行拆。空行必须原样保留：早先直接 continue 跳过，选中一段
    // 带空行的文字后，空行会连同它造成的段落分隔一起消失，几段内容被
    // 挤成一段。空行保持为空行即可，不要给它加前缀（加了会变成 `> `
    // 这种空引用行）。
    final srcLines = selected.isEmpty ? <String>[''] : selected.split('\n');
    final prefixed = <String>[];
    var n = 1;
    for (final l in srcLines) {
      if (l.trim().isEmpty) {
        prefixed.add('');
        continue;
      }
      // 前缀要加在行首缩进之后。原行本身带缩进时（粘贴进来的代码、
      // 手工排的子项），直接拼在行首会把缩进推到前缀后面，变成
      // `>    缩进的内容`，渲染出来的引用层级就乱了。
      final indent = l.substring(0, l.length - l.trimLeft().length);
      final content = l.substring(indent.length);
      prefixed.add('$indent$prefix${numbered ? '$n. ' : ''}$content');
      if (numbered) n++;
    }
    if (prefixed.isEmpty) prefixed.add(numbered ? '1. ' : prefix);
    final body = prefixed.join('\n');

    // 前后各留一个空行，但要避免已经有空行时重复叠加。
    final needBefore = start > 0 && !text.substring(0, start).endsWith('\n\n');
    final needAfter =
        end < text.length && !text.substring(end).startsWith('\n\n');
    final head = needBefore ? (text[start - 1] == '\n' ? '\n' : '\n\n') : '';
    final tail = needAfter
        ? (text[end] == '\n' ? '\n' : '\n\n')
        : (end >= text.length ? '\n' : '');

    final replacement = '$head$body$tail';
    final newText = text.replaceRange(start, end, replacement);
    _ctrl.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: start + replacement.length,
      ),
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
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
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
          focusNode: _focusNode,
          minLines: widget.minLines,
          maxLines: widget.maxLines,
          keyboardType: TextInputType.multiline,
          decoration: InputDecoration(
            hintText: widget.hint,
            border: widget.borderless
                ? InputBorder.none
                : const OutlineInputBorder(),
            contentPadding:
                widget.borderless ? EdgeInsets.zero : const EdgeInsets.all(12),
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
          // 站点官方用 `_` 作斜体定界符（P.italic.suffix），跟排行星号会
          // 和粗体 `**` 撞车，所以这里也用下划线。
          _toolButton(Icons.format_italic, '斜体', () => _wrap('_', '_')),
          _toolButton(Icons.strikethrough_s, '删除线', () => _wrap('~~', '~~')),
          _toolButton(
              Icons.code, '代码', () => _wrap('`', '`', placeholder: '代码')),
          _toolButton(Icons.format_quote, '引用', () => _insertBlock('> ')),
          _toolButton(
              Icons.format_list_bulleted, '无序列表', () => _insertBlock('- ')),
          _toolButton(Icons.format_list_numbered, '有序列表',
              () => _insertBlock('', numbered: true)),
          _toolButton(Icons.title, '标题', () => _insertLine('### ')),
          _toolButton(Icons.link, '链接',
              () => _wrap('[', '](https://)', placeholder: '文字')),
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
