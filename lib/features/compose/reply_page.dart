import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../widgets/markdown_editor.dart';
import '../../widgets/markdown_preview.dart';
import '../auth/web_login_page.dart';
import '../../core/logger.dart';

/// 回帖页。
class ReplyPage extends StatefulWidget {
  const ReplyPage({
    Key? key,
    required this.discussionId,
    this.discussionTitle = '',
    this.quoteContent,
    this.quoteAuthor,
    this.postId,
    this.editingPost,
  }) : super(key: key);

  final String discussionId;
  final String discussionTitle;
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

class _ReplyPageState extends State<ReplyPage> {
  late final TextEditingController _contentCtrl;
  bool _submitting = false;
  bool _keepQuote = true;
  Timer? _draftTimer;

  String get _draftKey => '${AppConfig.kDraftReplyPrefix}${widget.discussionId}';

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
    _contentCtrl.dispose();
    super.dispose();
  }

  /// 恢复该讨论下未发送的回复草稿；无草稿则填入默认引用/提及。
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
    final text =
        draft.trim().isNotEmpty ? draft : _buildContent(keepQuote: true);
    _contentCtrl.text = text;
    _contentCtrl.selection = TextSelection.collapsed(offset: text.length);
  }

  void _scheduleDraftSave() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _saveDraft);
  }

  Future<void> _saveDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = _contentCtrl.text;
      if (text.trim().isEmpty) {
        await prefs.remove(_draftKey);
      } else {
        await prefs.setString(_draftKey, text);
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
    } catch (e, s) {
      AppLogger.instance.swallow('reply_page', '_clearDraft', e, s);
      // 忽略。
    }
  }

  bool get _hasQuote =>
      widget.quoteContent != null && widget.quoteContent!.isNotEmpty;

  /// 楼层提及（如 @"rsy"#p46054），与引用内容相互独立。
  String get _mention {
    final author = widget.quoteAuthor;
    if (widget.postId == null || widget.postId!.isEmpty) return '';
    final name = (author != null && author.isNotEmpty) ? author : '楼层';
    // 显示名可能带引号，会把 `@"..."#p` 的语法截断。
    return '@"${name.replaceAll('"', "'")}"#p${widget.postId}';
  }

  /// 引用块（> 前缀的 Markdown 引用）。
  String get _quote {
    final q = widget.quoteContent;
    if (q == null || q.isEmpty) return '';
    return q.split('\n').map((l) => '> $l').join('\n');
  }

  String _buildContent({required bool keepQuote}) {
    final parts = <String>[];
    if (_mention.isNotEmpty) parts.add(_mention);
    if (keepQuote && _quote.isNotEmpty) parts.add(_quote);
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? '编辑回复' : '回复'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : Text(_isEditing ? '保存' : '回复'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (widget.discussionTitle.isNotEmpty) ...[
            Text(
              widget.discussionTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),
          ],
          MarkdownEditor(
            controller: _contentCtrl,
            hint: _isEditing ? '修改回复内容…' : '输入回复内容…',
          ),
          // 实时预览：输入内容后即时渲染成正文样式。
          MarkdownPreview(controller: _contentCtrl),
          if (!_isEditing && _hasQuote) ...[
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              value: _keepQuote,
              onChanged: (v) {
                setState(() {
                  _keepQuote = v;
                  _contentCtrl.text = _buildContent(keepQuote: v);
                  _contentCtrl.selection = TextSelection.collapsed(
                      offset: _contentCtrl.text.length);
                });
              },
              title: const Text('保留引用内容',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              subtitle: Text(
                _keepQuote ? '保留 > 引用内容' : '已删除 > 引用，仅保留 @提及',
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
              secondary: Icon(
                _keepQuote ? Icons.format_quote : Icons.format_quote_outlined,
              ),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
