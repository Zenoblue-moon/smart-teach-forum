import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../core/design_tokens.dart';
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
  /// 标题框焦点：聚焦时优先保证标题完整可见，正文不许把它挤走。
  final _titleFocus = FocusNode();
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
    _titleFocus.addListener(_onTitleFocusChanged);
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
    _titleFocus.dispose();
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
      final secondaryIds =
          prefs.getStringList(AppConfig.kDraftComposeSecondaryIds) ??
              const <String>[];
      final aiSelected =
          prefs.getBool(AppConfig.kDraftComposeAiSelected) ?? false;
      if (!mounted) return;
      setState(() {
        if (title.isNotEmpty) _titleCtrl.text = title;
        if (content.isNotEmpty) _contentCtrl.text = content;
        _pendingPrimaryTagId = tagId;
        // 子版先放进来，等主板块恢复后 _secondaryIds 会按白名单过滤一遍，
        // 不属于这个主板块的旧 id 自然被剔掉。
        _secondaryIds
          ..clear()
          ..addAll(secondaryIds);
        _aiSelected = aiSelected;
        _hasDraft = title.isNotEmpty ||
            content.isNotEmpty ||
            (tagId != null && tagId.isNotEmpty) ||
            secondaryIds.isNotEmpty ||
            aiSelected;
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
        setState(() {
          _primary = t;
          // 子版按这个主板块过滤，草稿里残留的其它板块 id 一并清掉。
          final allowed = <String>{
            for (final c in _grouped[t] ?? const <Tag>[]) c.id,
          };
          _secondaryIds.removeWhere((sid) => !allowed.contains(sid));
        });
        break;
      }
    }
    _pendingPrimaryTagId = null;
  }

  /// 标题框聚焦/失焦时重算顶部区高度。
  void _onTitleFocusChanged() {
    if (mounted) setState(() {});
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
      // 子版也要存：只存主板块的话，重进时选好的子版全丢，
      // 用户得重新勾一遍。
      if (_secondaryIds.isEmpty) {
        await prefs.remove(AppConfig.kDraftComposeSecondaryIds);
      } else {
        await prefs.setStringList(
          AppConfig.kDraftComposeSecondaryIds,
          _secondaryIds.toList(),
        );
      }
      // AI 子版的勾选也一起存。它和普通子版是两个独立入口，
      // 只存 _secondaryIds 的话重进就丢了。
      if (_aiSelected) {
        await prefs.setBool(AppConfig.kDraftComposeAiSelected, true);
      } else {
        await prefs.remove(AppConfig.kDraftComposeAiSelected);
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
      await prefs.remove(AppConfig.kDraftComposeSecondaryIds);
      await prefs.remove(AppConfig.kDraftComposeAiSelected);
      if (mounted) setState(() => _hasDraft = false);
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

  /// 分区选择：左边一列主分区，右边一列它下面的子分区 + 附加板块。
  ///
  /// 以前是一个只有主分区的底部弹层，选完还得回到页面再选子版；
  /// 主分区和子分区本来就是一棵树，放在一个弹层里左右对照更快。
  Future<void> _pickPrimary() async {
    if (_parentTags.isEmpty) return;
    // 进来时左栏高亮当前主分区，没选过就落在第一个。
    var active = _primary ?? _parentTags.first;
    final picked = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          final scheme = Theme.of(ctx).colorScheme;
          final children = _grouped[active] ?? const <Tag>[];
          // 附加板块（AI 生成）并进右侧列表，它也是「这个主分区下能挂的标签」。
          final extras = <Tag>[
            if (_aiTag != null && _aiTag!.id != active.id) _aiTag!,
          ];
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.62,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                    child: Row(
                      children: [
                        const Text('选择板块',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                        const Spacer(),
                        TextButton(
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('取消'),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('确定'),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 左：主分区。给宽一点，板块名普遍四五个字，
                        // 132 会频繁省略号截断，读起来要靠猜。
                        SizedBox(
                          width: 168,
                          child: Container(
                            color: scheme.surfaceVariant.withOpacity(0.35),
                            child: ListView(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              children: [
                                for (final t in _parentTags)
                                  _boardSideItem(
                                    ctx,
                                    t,
                                    active: t.id == active.id,
                                    onTap: () => setSheet(() => active = t),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        // 右：子分区 + 附加板块
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    14, 2, 14, 8),
                                child: Text('可选',
                                    style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant)),
                              ),
                              if (children.isEmpty && extras.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Text(
                                    '这个板块没有子分区，选定后在下方继续填写即可',
                                    style: TextStyle(
                                        fontSize: 13,
                                        color: scheme.onSurfaceVariant),
                                  ),
                                ),
                              for (final c in children)
                                _childSideItem(
                                  ctx,
                                  c,
                                  selected: _secondaryIds.contains(c.id),
                                  onTap: () => setSheet(() {
                                    if (_secondaryIds.contains(c.id)) {
                                      _secondaryIds.remove(c.id);
                                    } else if (_secondaryIds.length < 3) {
                                      _secondaryIds.add(c.id);
                                    }
                                  }),
                                ),
                              for (final e in extras)
                                _childSideItem(
                                  ctx,
                                  e,
                                  selected: _aiSelected,
                                  // 附加板块是单选开关，不是多选。
                                  onTap: () => setSheet(() {
                                    _aiSelected = !_aiSelected;
                                  }),
                                  trailing: '附加',
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (picked == true) {
      setState(() {
        // 只保留属于新主分区的子版。原来这里是「换了主分区就整块清空」，
        // 首次选择时 _primary 还是 null，和 active 必然不同，于是刚在
        // 弹层里勾好的子版出门就被清光——第一次选板块永远存不住子版。
        final allowed = <String>{
          for (final c in _grouped[active] ?? const <Tag>[]) c.id,
        };
        _secondaryIds.removeWhere((id) => !allowed.contains(id));
        // 只有主板块真的换了才清 AI 子版。原来写成拿 _aiTag.id 和 active
        // 比，两者永远不同，于是每次打开弹层都把勾选抹掉。
        final changed = _primary?.id != active.id;
        if (changed && _aiTag != null && _aiTag!.id != active.id) {
          _aiSelected = false;
        }
        _primary = active;
      });
      // 选板块不会触发文本框监听，草稿得显式存一次，
      // 否则这次选的子版/AI 子版在重进时全没了。
      _scheduleDraftSave();
    }
  }

  /// 左栏的一项主分区。
  Widget _boardSideItem(
    BuildContext ctx,
    Tag tag, {
    required bool active,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(ctx).colorScheme;
    // 主栏统一用主题色：十几个板块各带一种官网色，排在一起像调色盘，
    // 反而看不出哪个是当前选中的。层级只靠底色和字重区分。
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: active ? scheme.surface : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: active ? scheme.primary : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(10, 12, 8, 12),
        child: Row(
          children: [
            Icon(TagIcons.of(tag), size: 17,
                color: active ? scheme.primary : scheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tag.name,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 右栏的一项子分区 / 附加板块。
  Widget _childSideItem(
    BuildContext ctx,
    Tag tag, {
    required bool selected,
    required VoidCallback onTap,
    String? trailing,
  }) {
    final scheme = Theme.of(ctx).colorScheme;
    // 和主栏一致：图标、勾选一律主题色，不再取各板块自己的官网色。
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Row(
          children: [
            Icon(TagIcons.of(tag), size: 17,
                color: selected ? scheme.primary : scheme.onSurfaceVariant),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                tag.name,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight:
                      selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ),
            if (trailing != null)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Text(
                  trailing,
                  style: TextStyle(
                      fontSize: 11, color: scheme.onSurfaceVariant),
                ),
              ),
            const SizedBox(width: 6),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked,
              size: 18,
              color: selected
                  ? scheme.primary
                  : scheme.onSurfaceVariant.withOpacity(0.5),
            ),
          ],
        ),
      ),
    );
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

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.close),
          tooltip: '关闭',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('发布图文'),
        actions: [
          // 删除草稿的入口不放在这里了：顶栏挤三个按钮，最危险的
          // 「删」贴着「发布」，误触代价太大。改成回列表后浮在发布按钮上方的草稿条。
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
      // 正文高度按实际剩余空间算：LayoutBuilder 拿到 body 可用高度，
      // 上方信息区最多吃 45%，剩下的全给正文。
      body: LayoutBuilder(
        builder: (context, viewport) {
          final kb = MediaQuery.of(context).viewInsets.bottom;
          // 顶部区的高度上限。三个档：
          // 1) 正在标题框打字：让标题完整露出来，但至少给正文留 56，
          //    免得正文整个塌成 0（想切回正文点一下就跳回来了）。
          // 2) 键盘弹起（在正文里打字）：保住分区行 + 标题，正文滚动。
          // 3) 平时：顶部区最多吃 45%。
          final focusCap = (viewport.maxHeight - 56).clamp(140.0, 400.0);
          final upperCap = _titleFocus.hasFocus
              ? focusCap
              : kb > 0
                  ? (viewport.maxHeight - 120).clamp(140.0, viewport.maxHeight)
                  : viewport.maxHeight * 0.45;
          return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 顶部信息区整块可滚：标题跟着一起滚，不再单独钉住。
            // 子版选择已经收进分区弹层，这里只剩分区行和标题，通常很矮。
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: upperCap,
              ),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 已选子版以小胶囊排在分区行上方：分区行只显示主板，
                    // 选了哪些子版得能一眼看到，不用再点开弹层确认。
                    if (_primary != null && _selectedChips.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final t in _selectedChips)
                              _selectedChip(t, scheme),
                          ],
                        ),
                      ),
                    _buildTargetRow(context, scheme),
                    const Divider(height: 1),
                    const SizedBox(height: 8),
                    _buildTitleField(scheme),
                    const Divider(height: 1),
                  ],
                ),
              ),
            ),
            // 正文吃剩下的全部高度，键盘弹起时自动跟着缩。
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_previewing)
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _contentCtrl,
                        builder: (context, value, _) {
                          if (value.text.trim().isEmpty) {
                            return Padding(
                              padding:
                                  const EdgeInsets.symmetric(vertical: 24),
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
          );
        },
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

  /// 已选子版 + 附加板块，用于分区行上方那排小胶囊。
  List<Tag> get _selectedChips {
    final out = <Tag>[];
    final parent = _primary;
    if (parent == null) return out;
    for (final c in _grouped[parent] ?? const <Tag>[]) {
      if (_secondaryIds.contains(c.id)) out.add(c);
    }
    if (_aiSelected && _aiTag != null && _aiTag!.id != parent.id) {
      out.add(_aiTag!);
    }
    return out;
  }

  /// 已选标签的小胶囊，只做展示。
  Widget _selectedChip(Tag tag, ColorScheme scheme) {
    final c = Color(Tag.parseColor(tag.color) ?? 0xFF26A03D);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Color.alphaBlend(
      c.withOpacity(isDark ? 0.18 : 0.12),
      scheme.surface,
    );
    // 只做展示，不带删除：去掉子版请点分区行重新选，
    // 一排小胶囊上再挂 × 容易误触。
    return Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(TagIcons.of(tag), size: 11, color: AppTokens.readableOn(c, bg)),
            const SizedBox(width: 4),
            Text(
              tag.name,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: AppTokens.readableOn(c, bg),
              ),
            ),
          ],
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
        // 未选时整行就是「点击选择分区」，选中后换成板块名；
        // 图标和文字并排居中，不再占满整行右对齐，也不留右侧箭头。
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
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
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  selected?.name ??
                      (_loadingTags ? '加载中…' : '点击选择分区'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: selected == null
                        ? scheme.onSurface
                        : scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 标题：无边框，只在接近上限时才显示字数。
  Widget _buildTitleField(ColorScheme scheme) {
    return TextField(
      controller: _titleCtrl,
      focusNode: _titleFocus,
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
  void _wrap(String marker, {String? suffix, String placeholder = '文字'}) {
    _editorKey.currentState?.wrapSelection(marker, suffix ?? marker,
        placeholder: placeholder);
  }

  Widget _toolItem(IconData icon, String label, VoidCallback onTap) {
    // 图标下面的功能名。工具栏本来就是一排只有图标的方块，不熟悉的话
    // 得长按看 tooltip 才能认出「黑幕」「剧透」这些站点特有按钮。
    // 可由 设置 → 外观 里的开关关掉，关掉后回到纯图标。
    final showLabels =
        context.watch<SettingsState>().toolbarLabels;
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
              Icon(icon, size: 21),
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

  /// 「＋」里的低频格式项。Dart 2.18 没有 record，用个小类代劳。
  ///
  /// 名称取自站点中文包：spoiler_inline 是「黑幕」，spoiler_block 是「折叠文本」，
  /// horizontal_rule 是「分割线」。
  static const List<_MoreTool> _moreTools = [
    // [details=标题]内容[/details]，App 的渲染层已支持这种折叠块。
    _MoreTool('折叠文本', Icons.expand_more, 'details'),
    _MoreTool('代码块', Icons.terminal, '```'),
    _MoreTool('分割线', Icons.horizontal_rule, '---'),
    // 站点语法是 [sub]…[/sub]；`~` 在 Markdown 里是删除线，会撞车。
    _MoreTool('下标', Icons.subscript, 'sub'),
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
    // 下标是 BBcode 成对标签，得连方括号一起插。
    if (action == 'sub') {
      _wrap('[sub]', suffix: '[/sub]', placeholder: '文字');
      return;
    }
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
