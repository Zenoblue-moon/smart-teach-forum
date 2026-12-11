import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../widgets/markdown_editor.dart';
import '../auth/web_login_page.dart';

/// 回帖页。
class ReplyPage extends StatefulWidget {
  const ReplyPage({
    Key? key,
    required this.discussionId,
    this.discussionTitle = '',
    this.quoteContent,
    this.quoteAuthor,
    this.postId,
  }) : super(key: key);

  final String discussionId;
  final String discussionTitle;
  final String? quoteContent;
  final String? quoteAuthor;

  /// 被回复楼层的帖子 id，用于生成帖子提及（@xxx#p{id}）。
  final String? postId;

  @override
  State<ReplyPage> createState() => _ReplyPageState();
}

class _ReplyPageState extends State<ReplyPage> {
  late final TextEditingController _contentCtrl;
  bool _submitting = false;
  bool _keepQuote = true;
  Timer? _draftTimer;

  String get _draftKey => '${AppConfig.kDraftReplyPrefix}${widget.discussionId}';

  @override
  void initState() {
    super.initState();
    _contentCtrl = TextEditingController();
    _restoreDraft();
    _contentCtrl.addListener(_scheduleDraftSave);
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
    } catch (_) {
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
    } catch (_) {
      // 忽略。
    }
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_draftKey);
    } catch (_) {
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
    return '@"$name"#p${widget.postId}';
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
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('请输入回复内容')));
      return;
    }

    setState(() => _submitting = true);
    try {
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
        SnackBar(content: Text('回复失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('回复'),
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
                  : const Text('回复'),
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
          MarkdownEditor(controller: _contentCtrl, hint: '输入回复内容…'),
          if (_hasQuote) ...[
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
