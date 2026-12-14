import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../core/tag_icons.dart';
import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../widgets/markdown_editor.dart';
import '../../widgets/markdown_preview.dart';
import '../../widgets/compose_actions.dart';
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
  /// 底部工具栏要通过它调用编辑器的插入/上传能力。
  final GlobalKey<MarkdownEditorState> _editorKey = GlobalKey<MarkdownEditorState>();
  final _contentCtrl = TextEditingController();

  List<Tag> _parentTags = [];
  Map<Tag, List<Tag>> _grouped = {};
  Tag? _primary;
  Tag? _aiTag;
  bool _aiSelected = false;
  /// 预览开关：打开后正文区换成渲染结果，工具栏按钮不再可点。
  bool _previewing = false;
  final Set<String> _secondaryIds = {};

  bool _loadingTags = true;
  bool _submitting = false;

  Timer? _draftTimer;
  String? _pendingPrimaryTagId;

  /// 是否已存在已保存的草稿。存在时顶栏才显示「删除草稿」。
  ///
  /// 不能用输入框是否为空来判断：草稿是异步写盘的，用户输入后 600ms
  /// 才落盘，中间这段时间不算「已有草稿」。
  bool _hasDraft = false;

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
        // 读出任意一项即视为已有草稿，顶栏显示删除入口。
        _hasDraft = title.isNotEmpty ||
            content.isNotEmpty ||
            (tagId != null && tagId.isNotEmpty);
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
      // 有任何内容才显示删除入口；全空时草稿等于不存在。
      final has = _titleCtrl.text.trim().isNotEmpty ||
          _contentCtrl.text.trim().isNotEmpty ||
          _primary != null;
      if (mounted && has != _hasDraft) {
        setState(() => _hasDraft = has);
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
      if (mounted) setState(() => _hasDraft = false);
    } catch (e, s) {
      AppLogger.instance.swallow('compose_discussion_page', '_clearDraft', e, s);
      // 忽略。
    }
  }

  /// 删除草稿前的二次确认。删掉后输入内容也一并清空，
  /// 否则用户以为已丢弃，实际还留在输入框里。
  Future<void> _confirmClearDraft() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除草稿？'),
        content: const Text('已自动保存的标题、正文和板块选择都会被清空，且无法恢复。'),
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
    setState(() {
      _titleCtrl.clear();
      _contentCtrl.clear();
      _primary = null;
    });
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
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
              child: Row(
                children: const [
                  Text('选择板块',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                  SizedBox(width: 8),
                  Text('必选',
                      style: TextStyle(fontSize: 12, color: Colors.grey)),
                ],
              ),
            ),
            for (final t in _parentTags)
              ListTile(
                // 版区图标代替原来的小圆点：与网页版一致，也更容易辨形。
                leading: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Color(Tag.parseColor(t.color) ?? 0xFF26A03D)
                        .withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    TagIcons.of(t),
                    size: 20,
                    color: TagIcons.of(t).codePoint ==
                            Icons.label_outline.codePoint
                        ? Theme.of(ctx).colorScheme.onSurfaceVariant
                        : Color(Tag.parseColor(t.color) ?? 0xFF26A03D),
                  ),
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
      // 先取好 messenger 再 pop：pop 之后本页 context 已失效，
      // 再用它找 ScaffoldMessenger 会拿不到（表现为提示不显示）。
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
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
    final scheme = Theme.of(context).colorScheme;
    final children = _primary != null ? _grouped[_primary] ?? [] : <Tag>[];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: '关闭',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('发布图文'),
        actions: [
          // 有草稿时在提交按钮左边多一个删除草稿的入口。
          if (_hasDraft) ...[
            ComposeBarButton(
              label: '删除草稿',
              icon: Icons.delete_outline,
              danger: true,
              onPressed: _confirmClearDraft,
            ),
            const SizedBox(width: 8),
          ],
          // 预览用文字方框按钮，和提交按钮同一高度。
          ComposeBarButton(
            label: _previewing ? '继续编辑' : '预览',
            onPressed: () => setState(() => _previewing = !_previewing),
          ),
          const SizedBox(width: 8),
          ComposeBarButton(
            label: '发布',
            filled: true,
            busy: _submitting,
            onPressed: _submitting ? null : _submit,
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 顶部信息区可滚动：标题自动换行后会变高，板块多时也会堆几行，
          // 固定高度会被挤压甚至溢出。
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.42,
            ),
            // 不再给整块内容加统一左右内边距：那样「分区」行的箭头会被
            // 顶离屏幕边缘 16，中间空出一截。改为各行自己管理内边距，
            // 需要贴边的行（分区）不留，文字块各自补 16 保持对齐。
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                _buildTargetRow(context, scheme),
                const Divider(height: 1),
                if (_primary != null && children.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _buildSecondarySection(children, scheme),
                ],
                if (_aiTag != null &&
                    _primary != null &&
                    _primary!.id != _aiTag!.id) ...[
                  const SizedBox(height: 12),
                  _buildAiSection(scheme),
                ],
                const SizedBox(height: 8),
                _buildTitleField(scheme),
                const Divider(height: 1),
                ],
              ),
            ),
          ),
          // 正文占满剩余高度，和截图的发帖页一样：上面只有几行信息，
          // 下面整片都是写内容的地方。
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 编辑与预览互斥，和网页版一样：预览时整块换成渲染结果，
                  // 不再把预览挂在正文下面挤占空间。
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
                      hint: '正文',
                      // 默认只占 6 行：12 行时一进页面就顶掉大半屏，
                      // 空正文却要上下滑才能看到底。内容变长仍会自然增高。
                      minLines: 6,
                      maxLines: 40,
                      showToolbar: false,
                      borderless: true,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      // bottomNavigationBar 不随键盘上移：Scaffold 里 resizeToAvoidBottomInset
      // 只压缩 body，底栏坐标始终按 size.height 算，键盘会直接盖住工具栏。
      // 这里按键盘高度补足底部内边距，把工具栏顶到键盘上方。
      bottomNavigationBar: AnimatedPadding(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: _buildToolbar(scheme),
      ),
    );
  }

  /// 「发布到」一行：左侧图标块 + 右侧板块名 / 引导语。
  Widget _buildTargetRow(BuildContext context, ColorScheme scheme) {
    final selected = _primary;
    final tagColor = selected == null
        ? scheme.primary
        : Color(Tag.parseColor(selected.color) ?? 0xFF26A03D);

    return InkWell(
      onTap: _loadingTags ? null : _pickPrimary,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: tagColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                selected == null ? Icons.add : TagIcons.of(selected),
                size: 22,
                color: tagColor,
              ),
            ),
            const SizedBox(width: 14),
            Text(
              '分区',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 12),
            // 引导语紧跟在左，靠右的箭头单独占位，中段留白由 Expanded 吃掉。
            Expanded(
              child: Text(
                selected?.name ??
                    (_loadingTags ? '加载中…' : '选择合适的分区'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 13,
                  color: selected == null
                      ? scheme.onSurfaceVariant
                      : scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right,
                size: 20, color: scheme.onSurfaceVariant),
          ],
        ),
      ),
    );
  }

  /// 标题：无边框，只在接近上限时才显示字数。
  Widget _buildTitleField(ColorScheme scheme) {
    return TextField(
      controller: _titleCtrl,
      maxLength: 100,
      // 标题不设固定高度：长标题自动折行，输入框跟着长高。
      // 单行 TextField 会把长标题横向滚动，看不到全貌。
      minLines: 1,
      maxLines: null,
      keyboardType: TextInputType.text,
      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        hintText: '标题',
        hintStyle: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant.withOpacity(0.5),
        ),
        border: InputBorder.none,
        counterText: '',
        // 外层不再统一加左右内边距，这里补回来，标题才和上下文字块对齐。
        contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      ),
    );
  }

  /// 子板块：胶囊多选。
  Widget _buildSecondarySection(List<Tag> children, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('子板块（可选，最多 3 个）',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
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
      ),
    );
  }

  /// 附加板块（AI 生成）。
  Widget _buildAiSection(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('附加板块（可选）',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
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
      ),
    );
  }

  /// 底部工具栏：按网页版编辑器（富文本模式）的按钮顺序排列。
  ///
  /// 顺序取自站点 askvortsov-rich-text 扩展的注册表中 priority 降序：
  /// 标题 H、B、I、代码、引用、链接、图片、无序列表、有序列表，再加「＋」。
  /// 「＋」里收起的部分是删除线、上下标、剧透、代码块等低频项。
  Widget _buildToolbar(ColorScheme scheme) {
    // 键盘弹起时底部空间已经由外层 AnimatedPadding 让出，这里再让 SafeArea
    // 加一遍手势区就会多出一截空白。
    final kb = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      bottom: kb == 0,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(color: scheme.onSurface.withOpacity(0.12)),
          ),
        ),
        // 项目较多，横向可滚动，避免小屏挤成一条缝。
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              _toolItem(Icons.title, '标题',
                  () => _editorKey.currentState?.insertLinePrefix('# ')),
              _toolItem(Icons.format_bold, '粗体', () => _wrap('**')),
              _toolItem(Icons.format_italic, '斜体', () => _wrap('_')),
              _toolItem(Icons.format_strikethrough, '删除线', () => _wrap('~~')),
              _toolItem(Icons.format_quote, '引用',
                  () => _editorKey.currentState?.insertLinePrefix('> ')),
              // 「黑幕」= 站点中文包里 spoiler_inline 的叫法，不是警告。
              _toolItem(Icons.visibility_off_outlined, '黑幕',
                  () => _editorKey.currentState?.insertSpoiler()),
              _toolItem(Icons.code, '行内代码', () => _wrap('`')),
              _toolItem(Icons.link, '链接',
                  () => _editorKey.currentState?.insertLink()),
              _toolItem(Icons.image_outlined, '图片',
                  () => _editorKey.currentState?.pickAndUploadImage()),
              _toolItem(Icons.format_list_bulleted, '无序列表',
                  () => _editorKey.currentState?.insertLinePrefix('- ')),
              _toolItem(Icons.format_list_numbered, '有序列表',
                  () => _editorKey.currentState?.insertLinePrefix('1. ')),
              _toolItem(Icons.alternate_email, '提及',
                  () => _editorKey.currentState?.insertLinePrefix('@')),
              _toolItem(Icons.emoji_emotions_outlined, '表情', _insertEmoji),
              _toolItem(Icons.more_horiz, '更多', _showMoreTools),
            ],
          ),
        ),
      ),
    );
  }

  /// 用成对标记包住选区（或插入占位文字）。
  void _wrap(String marker, {String placeholder = '文字'}) {
    _editorKey.currentState?.wrapSelection(marker, marker, placeholder: placeholder);
  }

  Widget _toolItem(IconData icon, String label, VoidCallback onTap) {
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Icon(icon, size: 21),
        ),
      ),
    );
  }

  /// 「＋」里的低频格式项。Dart 2.18 没有 record，用个小类代劳。
  ///
  /// 名称取自站点中文包：spoiler_inline 是「黑幕」，spoiler_block 是「折叠文本」，
  /// horizontal_rule 是「分割线」。
  static const List<_MoreTool> _moreTools = [
    // [details=标题]内容[/details]，App 的渲染层已支持这种折叠块。
    _MoreTool('折叠文本', Icons.expand_more, 'details'),
    _MoreTool('代码块', Icons.terminal, '```'),
    _MoreTool('分割线', Icons.horizontal_rule, '---'),
    _MoreTool('下标', Icons.subscript, '~'),
  ];

  /// 「＋」：网页版把它收起的那几个低频格式放这里。
  Future<void> _showMoreTools() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final item in _moreTools)
              ListTile(
                leading: Icon(item.icon),
                title: Text(item.label),
                onTap: () => Navigator.pop(ctx, item.marker),
              ),
          ],
        ),
      ),
    );
    if (action == null || !mounted) return;
    // 代码块和分隔线要独占行，先换行再插入。
    if (action == '```' || action == '---') {
      final editor = _editorKey.currentState;
      if (editor == null) return;
      editor.wrapSelection('\n$action\n', '\n', placeholder: action == '```' ? '代码' : '');
      return;
    }
    _wrap(action);
  }

  /// 常用表情：取自站点 flarum-emoji 扩展内置的 shortcode 表，
  /// 按「笑脸 / 手势 / 心与符号 / 物品与庆祝」排布，点一下插到光标处。
  static const List<String> _emojis = [
    '😄', '😂', '😆', '🤣', '🙂', '🙃', '😉', '😊',
    '😇', '😍', '🤩', '😘', '😗', '☺️', '😋', '😛',
    '😜', '😝', '🤑', '🤭', '🤫', '🤔', '🤐', '🤨',
    '😐️', '😑', '😶', '😏', '😒', '😬', '🤥', '😌',
    '😔', '😪', '🤤', '😴', '😷', '🤒', '🤕', '🤢',
    '🤧', '🥵', '🥶', '🥴', '😵', '🤯', '🥳', '😈',
    '👿', '👹', '💀', '👻', '👽️', '🤖', '👋', '🤚',
    '👌', '🤌', '✌️', '🤟', '🤘', '🤙', '👈️', '👉️',
    '👆️', '👇️', '👍️', '👎️', '✊', '👊', '🤛', '👏',
    '🙌', '👐', '🤝', '🙏', '✍️', '💅', '💪', '👂️',
    '👃', '👀', '👁️', '🧠', '🦵', '❤️', '💔', '💕',
    '💖', '💗', '💙', '💚', '💛', '💜', '🖤', '💯',
    '💢', '💥', '💫', '💦', '💨', '🕳️', '💣️', '💬',
    '💭', '💤', '🔥', '✨', '⭐️', '🌟', '🎉', '🎊',
    '🎈', '🎁', '👑', '🏆️', '🔔', '📝', '📌', '🔒️',
    '🔑', '🔍️', '🔗', '🚀', '💡', '⚠️', '❌', '❓️',
    '❗️', '☕️', '🍺', '🍰', '🎂',
  ];

  Future<void> _insertEmoji() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      // 一百多个表情铺开会很长，给个固定高度让它自己滚。
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.5,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                child: Row(
                  children: [
                    const Text('表情',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 8,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                  ),
                  itemCount: _emojis.length,
                  itemBuilder: (_, i) => InkWell(
                    onTap: () => Navigator.pop(ctx, _emojis[i]),
                    borderRadius: BorderRadius.circular(8),
                    child: Center(
                      child: Text(_emojis[i],
                          style: const TextStyle(fontSize: 24)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    final editor = _editorKey.currentState;
    if (editor == null) return;
    // 借编辑器已有的插入逻辑：前后缀为空就等同于在光标处插入文本。
    editor.wrapSelection('', '', placeholder: picked);
  }

}

/// 工具栏「＋」菜单里的一项。
class _MoreTool {
  const _MoreTool(this.label, this.icon, this.marker);

  final String label;
  final IconData icon;
  final String marker;
}
