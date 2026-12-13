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
import '../../widgets/tag_chip.dart';
import '../auth/web_login_page.dart';
import '../../core/logger.dart';

/// 发布新讨论。
class ComposeDiscussionPage extends StatefulWidget {
  const ComposeDiscussionPage({Key? key}) : super(key: key);

  @override
  State<ComposeDiscussionPage> createState() => _ComposeDiscussionPageState();
}

class _ComposeDiscussionPageState extends State<ComposeDiscussionPage> {
  final _titleCtrl = TextEditingController();
  final _contentCtrl = TextEditingController();

  List<Tag> _parentTags = [];
  Map<Tag, List<Tag>> _grouped = {};
  Tag? _primary;
  Tag? _aiTag;
  bool _aiSelected = false;
  final Set<String> _secondaryIds = {};

  bool _loadingTags = true;
  bool _submitting = false;

  Timer? _draftTimer;
  String? _pendingPrimaryTagId;

  @override
  void initState() {
    super.initState();
    _loadTags();
    _restoreDraft();
    _titleCtrl.addListener(_scheduleDraftSave);
    _contentCtrl.addListener(_scheduleDraftSave);
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  // ---------------- 草稿 ----------------

  /// 恢复上次未发布的输入内容。
  Future<void> _restoreDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final title = prefs.getString(AppConfig.kDraftComposeTitle) ?? '';
      final content = prefs.getString(AppConfig.kDraftComposeContent) ?? '';
      final tagId = prefs.getString(AppConfig.kDraftComposeTagIds);
      if (!mounted) return;
      setState(() {
        if (title.isNotEmpty) _titleCtrl.text = title;
        if (content.isNotEmpty) _contentCtrl.text = content;
        _pendingPrimaryTagId = tagId;
      });
      _tryApplyPendingPrimary();
    } catch (e, s) {
      AppLogger.instance.swallow('compose_discussion_page', '_restoreDraft', e, s);
      // 忽略草稿读取失败。
    }
  }

  /// 标签加载完成后，若草稿里记录了主板块，则恢复选中。
  void _tryApplyPendingPrimary() {
    final id = _pendingPrimaryTagId;
    if (id == null || id.isEmpty || _parentTags.isEmpty) return;
    for (final t in _parentTags) {
      if (t.id == id) {
        setState(() => _primary = t);
        break;
      }
    }
    _pendingPrimaryTagId = null;
  }

  void _scheduleDraftSave() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _saveDraft);
  }

  Future<void> _saveDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConfig.kDraftComposeTitle, _titleCtrl.text);
      await prefs.setString(AppConfig.kDraftComposeContent, _contentCtrl.text);
      if (_primary != null) {
        await prefs.setString(AppConfig.kDraftComposeTagIds, _primary!.id);
      } else {
        await prefs.remove(AppConfig.kDraftComposeTagIds);
      }
    } catch (e, s) {
      AppLogger.instance.swallow('compose_discussion_page', '_saveDraft', e, s);
      // 忽略。
    }
  }

  Future<void> _clearDraft() async {
    _draftTimer?.cancel();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConfig.kDraftComposeTitle);
      await prefs.remove(AppConfig.kDraftComposeContent);
      await prefs.remove(AppConfig.kDraftComposeTagIds);
    } catch (e, s) {
      AppLogger.instance.swallow('compose_discussion_page', '_clearDraft', e, s);
      // 忽略。
    }
  }

  Future<void> _loadTags() async {
    try {
      final tags = await ForumService.instance.getTags();
      final grouped = ForumService.groupTags(tags);
      Tag? aiTag;
      for (final t in tags) {
        if (t.slug == 'ai-generate') {
          aiTag = t;
          break;
        }
      }
      if (!mounted) return;
      setState(() {
        _grouped = grouped;
        _parentTags = grouped.keys.toList();
        _aiTag = aiTag;
        _loadingTags = false;
      });
      _tryApplyPendingPrimary();
    } catch (e, s) {
      AppLogger.instance.swallow('compose_discussion_page', '_loadTags', e, s);
      if (!mounted) return;
      setState(() => _loadingTags = false);
    }
  }

  Future<void> _pickPrimary() async {
    final selected = await showModalBottomSheet<Tag>(
      context: context,
      builder: (ctx) => ListView(
        children: [
          const Padding(
            padding: EdgeInsets.all(16),
            child: Text('选择主板块（必选）',
                style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final t in _parentTags)
            ListTile(
              leading: CircleAvatar(
                radius: 5,
                backgroundColor:
                    Color(Tag.parseColor(t.color) ?? 0xFF26A03D),
              ),
              title: Text(t.name),
              subtitle: t.description.isNotEmpty
                  ? Text(t.description,
                      maxLines: 1, overflow: TextOverflow.ellipsis)
                  : null,
              onTap: () => Navigator.pop(ctx, t),
            ),
          const SizedBox(height: 8),
        ],
      ),
    );
    if (selected != null) {
      setState(() {
        _primary = selected;
        _secondaryIds.clear();
        _aiSelected = false;
      });
    }
  }

  Future<void> _submit() async {
    if (!context.read<AuthState>().isLoggedIn) {
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const WebLoginPage()),
      );
      if (ok != true) return;
      if (!mounted) return;
    }

    final title = _titleCtrl.text.trim();
    final content = _contentCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请输入标题')));
      return;
    }
    if (content.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请输入内容')));
      return;
    }
    if (_primary == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('请选择主板块')));
      return;
    }

    setState(() => _submitting = true);
    try {
      final tagIds = <String>[
        _primary!.id,
        ..._secondaryIds,
        if (_aiSelected && _aiTag != null && _aiTag!.id != _primary!.id)
          _aiTag!.id,
      ];
      await ForumService.instance.createDiscussion(
        title: title,
        content: content,
        tagIds: tagIds,
      );
      await _clearDraft();
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('发布成功')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('发布失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = _primary != null ? _grouped[_primary] ?? [] : <Tag>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('发帖'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ElevatedButton(
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('发布'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: '标题',
              hintText: '一句话说清楚主题',
              border: OutlineInputBorder(),
            ),
            maxLength: 100,
          ),
          const SizedBox(height: 8),
          // 板块选择
          InkWell(
            onTap: _loadingTags ? null : _pickPrimary,
            child: InputDecorator(
              decoration: const InputDecoration(
                labelText: '主板块（必选）',
                border: OutlineInputBorder(),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _primary?.name ?? '点击选择板块',
                      style: TextStyle(
                        color: _primary == null ? Colors.grey : null,
                      ),
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
          if (children.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('子板块（可选，最多 3 个）', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in children)
                  TagChip(
                    tag: c,
                    selected: _secondaryIds.contains(c.id),
                    onTap: () => setState(() {
                      if (_secondaryIds.contains(c.id)) {
                        _secondaryIds.remove(c.id);
                      } else if (_secondaryIds.length < 3) {
                        _secondaryIds.add(c.id);
                      }
                    }),
                  ),
              ],
            ),
          ],
          if (_aiTag != null &&
              _primary != null &&
              _primary!.id != _aiTag!.id) ...[
            const SizedBox(height: 12),
            const Text('附加板块（可选）', style: TextStyle(fontSize: 13)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                TagChip(
                  tag: _aiTag!,
                  selected: _aiSelected,
                  onTap: () => setState(() => _aiSelected = !_aiSelected),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          MarkdownEditor(controller: _contentCtrl, hint: '正文（支持 Markdown）…'),
          // 实时预览：输入内容后即时渲染成正文样式。
          MarkdownPreview(controller: _contentCtrl),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
