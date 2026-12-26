import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../widgets/editor_tools.dart';
import '../../widgets/markdown_editor.dart';
import '../../widgets/markdown_preview.dart';
import '../../widgets/compose_actions.dart';
import '../auth/web_login_page.dart';
import '../../core/logger.dart';

/// Flutter 3.0 的底部弹窗会移除顶部安全区，展开时从外层补回。
Future<T?> showReplySheet<T>(BuildContext context, ReplyPage editor) {
  final top = MediaQuery.of(context).viewPadding.top;
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    enableDrag: false,
    backgroundColor: Colors.transparent,
    elevation: 0,
    shape: const RoundedRectangleBorder(),
    builder: (_) => Padding(
      padding: EdgeInsets.only(top: top),
      child: editor,
    ),
  );
}

/// 回帖页。
class ReplyPage extends StatefulWidget {
  const ReplyPage({
    Key? key,
    required this.discussionId,
    this.quoteContent,
    this.quoteAuthor,
    this.postId,
    this.editingPost,
  }) : super(key: key);

  final String discussionId;

  /// 用户在楼层里选中一段文字后点「引用」带进来的原文。
  ///
  /// 只有这条路径会填它。普通点「回复」时为空，回复框里就只带楼层提及。
  final String? quoteContent;
  final String? quoteAuthor;

  /// 被回复楼层的帖子 id，用于生成帖子提及（@xxx#p{id}）。
  final String? postId;

  /// 非空时进入「编辑回复」模式：预填原文，提交走 PATCH，成功后把
  /// 服务端返回的新楼层 pop 回去，由列表就地替换。
  final Post? editingPost;

  @override
  State<ReplyPage> createState() => _ReplyPageState();
}

class _ReplyPageState extends State<ReplyPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _panel = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 230),
  );
  double _dragStart = 0;

  void _snap(bool expand) {
    _panel.animateTo(expand ? 1 : 0, curve: Curves.easeOutCubic);
  }

  void _endDrag(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final delta = _panel.value - _dragStart;
    _snap(velocity.abs() > 300
        ? velocity < 0
        : delta.abs() > .09
            ? delta > 0
            : _panel.value >= .5);
  }

  late final TextEditingController _contentCtrl;
  final GlobalKey<MarkdownEditorState> _editorKey =
      GlobalKey<MarkdownEditorState>();
  bool _submitting = false;

  /// 预览开关：打开后正文区换成渲染结果。
  bool _previewing = false;

  /// 是否已保存过草稿。存在时才显示「删除草稿」。
  bool _hasDraft = false;
  Timer? _draftTimer;

  String get _draftKey =>
      '${AppConfig.kDraftReplyPrefix}${widget.discussionId}';

  bool get _isEditing => widget.editingPost != null;

  @override
  void initState() {
    super.initState();
    _contentCtrl = TextEditingController();
    if (_isEditing) {
      // 编辑模式用原文回填，不读草稿：草稿是「新回复」的，混进来会串内容。
      final raw = widget.editingPost!.rawContent ?? '';
      _contentCtrl.text = raw;
      _contentCtrl.selection =
          TextSelection.collapsed(offset: _contentCtrl.text.length);
    } else {
      _restoreDraft();
      _contentCtrl.addListener(_scheduleDraftSave);
    }
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _panel.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  /// 恢复该讨论下未发送的回复草稿；无草稿则填入默认的楼层提及。
  Future<void> _restoreDraft() async {
    String draft = '';
    try {
      final prefs = await SharedPreferences.getInstance();
      draft = prefs.getString(_draftKey) ?? '';
    } catch (e, s) {
      AppLogger.instance.swallow('reply_page', '_restoreDraft', e, s);
      // 忽略。
    }
    if (!mounted) return;

    // 这次带进来的楼层提及（选中楼层点「引用」时生成）。
    final incoming = _buildContent();
    String text;
    if (draft.trim().isEmpty) {
      text = incoming;
    } else if (incoming.trim().isEmpty || draft.contains(incoming.trim())) {
      // 没有新提及，或草稿里已经有这同一段，直接用草稿，避免重复贴。
      text = draft;
    } else {
      // 已有草稿 + 这次又 @ 了别的楼层：追加到末尾。
      // 用户常常 @ 一层、返回、再 @ 另一层，攒着一起发。
      final tail = draft.endsWith('\n') ? '' : '\n\n';
      text = '$draft$tail$incoming';
    }
    setState(() {
      _contentCtrl.text = text;
      // 只有真正读到草稿才算「已有草稿」；默认的提及是自动生成的，不算。
      _hasDraft = draft.trim().isNotEmpty;
    });
    _contentCtrl.selection = TextSelection.collapsed(offset: text.length);
  }

  Future<bool> _beforeClose() async {
    if (_submitting) return false;
    if (!_isEditing && _draftTimer?.isActive == true) {
      _draftTimer?.cancel();
      await _saveDraft();
    }
    return true;
  }

  void _scheduleDraftSave() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _saveDraft);
  }

  Future<void> _saveDraft() async {
    try {
      final text = _contentCtrl.text;
      final prefs = await SharedPreferences.getInstance();
      if (text.trim().isEmpty) {
        await prefs.remove(_draftKey);
      } else {
        await prefs.setString(_draftKey, text);
      }
      final has = text.trim().isNotEmpty;
      if (mounted && has != _hasDraft) {
        setState(() => _hasDraft = has);
      }
    } catch (e, s) {
      AppLogger.instance.swallow('reply_page', '_saveDraft', e, s);
      // 忽略。
    }
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
      if (mounted) setState(() => _hasDraft = false);
    } catch (e, s) {
      AppLogger.instance.swallow('reply_page', '_clearDraft', e, s);
      // 忽略。
    }
  }

  /// 删除草稿前二次确认。确认后清空草稿并重置为默认的楼层提及。
  Future<void> _confirmClearDraft() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除草稿？'),
        content: const Text('已自动保存的回复内容会被清空，且无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
              primary: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _clearDraft();
    if (!mounted) return;
    // 回到默认的提及模板，而不是留一个空输入框。
    final text = _buildContent();
    setState(() {
      _contentCtrl.text = text;
      _contentCtrl.selection = TextSelection.collapsed(offset: text.length);
    });
  }

  /// 楼层提及（如 @"rsy"#p46054）。
  String get _mention {
    final author = widget.quoteAuthor;
    if (widget.postId == null || widget.postId!.isEmpty) return '';
    final name = (author != null && author.isNotEmpty) ? author : '楼层';
    // 显示名可能带引号，会把 `@"..."#p` 的语法截断。
    return '@"${name.replaceAll('"', "'")}"#p${widget.postId}';
  }

  /// 引用块（`> ` 前缀的 Markdown 引用）。
  ///
  /// 只有 `quoteContent` 有值时才生成，也就是「选中一段文字再点引用」
  /// 这一条路径。普通回复不会带引用块。
  String get _quote {
    final q = widget.quoteContent;
    if (q == null || q.isEmpty) return '';
    return q.split('\n').map((l) => '> $l').join('\n');
  }

  /// 自动填进正文的内容：楼层提及 + 选中的引用块。
  String _buildContent() {
    final parts = <String>[];
    if (_mention.isNotEmpty) parts.add(_mention);
    if (_quote.isNotEmpty) parts.add(_quote);
    return parts.isEmpty ? '' : '${parts.join('\n\n')}\n\n';
  }

  Future<void> _submit() async {
    if (!context.read<AuthState>().isLoggedIn) {
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const WebLoginPage()),
      );
      if (ok != true) return;
      if (!mounted) return;
    }

    final content = _contentCtrl.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_isEditing ? '内容不能为空' : '请输入回复内容')));
      return;
    }

    setState(() => _submitting = true);
    try {
      if (_isEditing) {
        final updated = await ForumService.instance
            .updatePost(widget.editingPost!.id, content);
        if (!mounted) return;
        // 服务端返回 204 时 updated 为 null，用本地内容兜底：保存确实成功，
        // 不能因为拿不到新楼层就报「保存失败」。
        Navigator.of(context)
            .pop(updated ?? widget.editingPost!.copyWithContent(content));
        return;
      }
      await ForumService.instance.createPost(
        discussionId: widget.discussionId,
        content: content,
      );
      await _clearDraft();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${_isEditing ? '保存' : '回复'}失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    return WillPopScope(
      onWillPop: _beforeClose,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: LayoutBuilder(builder: (context, bounds) {
            final full = bounds.maxHeight;
            // 键盘出现时尽量保留原有编辑面积，不重复计算系统底部边距。
            final half = math.min(full, math.max(220.0, (full + keyboard) / 2));
            final travel = full - half;
            return AnimatedBuilder(
              animation: _panel,
              builder: (context, _) {
                final expanded = travel == 0 || _panel.value == 1;
                final height = half + travel * _panel.value;
                return SizedBox(
                  key: const ValueKey('reply-panel'),
                  height: height,
                  child: ClipRRect(
                    borderRadius: BorderRadius.vertical(
                        top: Radius.circular(
                            travel == 0 ? 0 : 28 * (1 - _panel.value))),
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onVerticalDragStart: (_) {
                        _panel.stop();
                        _dragStart = _panel.value;
                      },
                      onVerticalDragUpdate: (details) {
                        if (travel > 0) {
                          _panel.value -= details.delta.dy / travel;
                        }
                      },
                      onVerticalDragEnd: _endDrag,
                      onVerticalDragCancel: () => _snap(_panel.value >= .5),
                      child: Material(
                        color: scheme.surface,
                        child: SafeArea(
                          top: false,
                          bottom: false,
                          child: Column(children: [
                            if (travel > 0)
                              Semantics(
                                button: true,
                                label: expanded ? '收回半屏' : '展开全屏',
                                child: InkWell(
                                  onTap: () => _snap(!expanded),
                                  child: SizedBox(
                                    key: const ValueKey('reply-handle'),
                                    height: 28,
                                    width: double.infinity,
                                    child: Center(
                                        child: Container(
                                      width: 36,
                                      height: 4,
                                      decoration: BoxDecoration(
                                        color: scheme.onSurfaceVariant
                                            .withOpacity(.45),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    )),
                                  ),
                                ),
                              ),
                            Expanded(child: _editor(scheme, expanded, height)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          }),
        ),
      ),
    );
  }

  Widget _editor(ColorScheme scheme, bool expanded, double height) {
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        primary: false,
        backgroundColor: scheme.surface,
        titleSpacing: 0,
        toolbarHeight: 48,
        leading: IconButton(
          icon: const Icon(Icons.close_rounded),
          tooltip: '关闭',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(_isEditing ? '编辑回复' : '回复'),
        actions: [
          // 编辑模式没草稿（直接读原文），不显示删除入口。
          if (_hasDraft && !_isEditing) ...[
            ComposeBarButton(
              label: '删除草稿',
              icon: Icons.delete_outline_rounded,
              danger: true,
              onPressed: _confirmClearDraft,
            ),
            const SizedBox(width: 8),
          ],
          ComposeBarButton(
            label: _previewing ? '继续编辑' : '预览',
            onPressed: () => setState(() => _previewing = !_previewing),
          ),
          const SizedBox(width: 8),
          ComposeBarButton(
            label: _isEditing ? '保存' : '回复',
            filled: true,
            busy: _submitting,
            onPressed: _submitting ? null : _submit,
          ),
          const SizedBox(width: 12),
        ],
      ),
      // 与发帖页统一的版式：正文占满剩余高度，工具条贴底。
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            // 整页可点：回复页正文区留白很大，正文短的时候下面一大片
            // 空白点下去没反应，得精准戳到文字才进得了输入框。这里整块
            // 铺一层点击，点哪都能开始打字。
            //
            // 用 behavior: translucent 是为了不挡掉里面已有的手势
            // （长按选中文字、滚动、预览里的链接点击都要照常）。
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                if (_previewing) return;
                _editorKey.currentState?.focus();
              },
              child: SingleChildScrollView(
                physics: expanded ? null : const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_previewing)
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _contentCtrl,
                        builder: (context, value, _) {
                          if (value.text.trim().isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 24),
                              child: Text(
                                '还没有内容可预览',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 14,
                                ),
                              ),
                            );
                          }
                          return MarkdownPreview(controller: _contentCtrl);
                        },
                      )
                    else
                      MarkdownEditor(
                        key: _editorKey,
                        controller: _contentCtrl,
                        hint: _isEditing ? '修改回复内容…' : '输入回复内容…',
                        showToolbar: false,
                        borderless: true,
                        // 和发帖页一致：默认 6 行，内容变长自动增高。
                        minLines: 6,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar:
          _previewing || height < 160 ? null : _buildToolbar(scheme),
    );
  }

  Widget _buildToolbar(ColorScheme scheme) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(color: scheme.onSurface.withOpacity(0.12)),
          ),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              _toolItem(Icons.title_rounded, '标题',
                  () => _editorKey.currentState?.insertLinePrefix('# ')),
              _toolItem(Icons.format_bold_rounded, '粗体', () => _wrap('**')),
              _toolItem(Icons.format_italic_rounded, '斜体', () => _wrap('_')),
              _toolItem(
                  Icons.format_strikethrough_rounded, '删除线', () => _wrap('~~')),
              _toolItem(Icons.format_quote_rounded, '引用',
                  () => _editorKey.currentState?.insertBlockPrefix('> ')),
              _toolItem(Icons.visibility_off_outlined, '黑幕',
                  () => _editorKey.currentState?.insertSpoiler()),
              _toolItem(Icons.code_rounded, '行内代码', () => _wrap('`')),
              _toolItem(Icons.link_rounded, '链接',
                  () => _editorKey.currentState?.insertLink()),
              _toolItem(Icons.image_outlined, '图片',
                  () => _editorKey.currentState?.pickAndUploadImage()),
              _toolItem(Icons.format_list_bulleted_rounded, '无序列表',
                  () => _editorKey.currentState?.insertBlockPrefix('- ')),
              _toolItem(
                  Icons.format_list_numbered_rounded,
                  '有序列表',
                  () => _editorKey.currentState
                      ?.insertBlockPrefix('', numbered: true)),
              _toolItem(Icons.alternate_email_rounded, '提及',
                  () => _editorKey.currentState?.insertAtCursor('@')),
              _toolItem(Icons.emoji_emotions_outlined, '表情', _insertEmoji),
              _toolItem(Icons.more_horiz, '更多', _showMoreTools),
            ],
          ),
        ),
      ),
    );
  }

  void _wrap(String marker, {String placeholder = '文字'}) {
    _editorKey.currentState
        ?.wrapSelection(marker, marker, placeholder: placeholder);
  }

  Future<void> _insertEmoji() async {
    final picked = await showEmojiPicker(context);
    if (picked == null || !mounted) return;
    // 前后缀为空就等同于在光标处插入文字。
    _editorKey.currentState?.wrapSelection('', '', placeholder: picked);
  }

  Future<void> _showMoreTools() async {
    final action = await showMoreTools(context);
    if (action == null || !mounted) return;
    final editor = _editorKey.currentState;
    if (editor == null) return;
    // 代码块和分隔线要独占一行，否则会粘在上一段末尾。
    if (action == '```' || action == '---') {
      editor.wrapSelection('\n$action\n', '\n',
          placeholder: action == '```' ? '代码' : '');
      return;
    }
    if (action == 'sub') {
      editor.wrapSelection('[sub]', '[/sub]', placeholder: '文字');
      return;
    }
    // 折叠块是站点的 BBcode 语法 `[details=标题]内容[/details]`。
    // 早先直接把 `details` 交给 _wrap，会插成 `detailsdetails`。
    if (action == 'details') {
      editor.wrapSelection('[details=标题]', '[/details]', placeholder: '内容');
      return;
    }
    _wrap(action);
  }

  Widget _toolItem(IconData icon, String label, VoidCallback onTap) {
    // 图标下面的功能名，和发帖页共用 设置 → 外观 里的同一个开关。
    //
    // 这里原本是纯图标 + Tooltip：工具栏一排方块，不熟悉的按钮（「黑幕」
    // 「剧透」这些站点特有的）只能长按看提示，设置里那个开关对回复页
    // 也不起作用。两边工具栏本来就是同一套按钮，样式必须跟着设置走。
    final showLabels = context.watch<SettingsState>().toolbarLabels;
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: showLabels ? 8 : 10,
            vertical: showLabels ? 6 : 8,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon,
                  size: 21, color: Theme.of(context).colorScheme.primary),
              if (showLabels) ...[
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, height: 1.1),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
