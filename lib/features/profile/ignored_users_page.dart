import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../core/tag_subscription.dart';
import '../../widgets/user_avatar.dart';

/// 我的屏蔽列表：已屏蔽的用户（fof/ignore-users）与已隐藏的板块
/// （fof/follow-tags 的「隐藏」档）。
class IgnoredUsersPage extends StatefulWidget {
  const IgnoredUsersPage({Key? key}) : super(key: key);

  @override
  State<IgnoredUsersPage> createState() => _IgnoredUsersPageState();
}

class _IgnoredUsersPageState extends State<IgnoredUsersPage> {
  final List<ForumUser> _items = [];
  final List<Tag> _hiddenTags = [];
  final ScrollController _scroll = ScrollController();
  final Set<String> _pending = {};
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      _loadMore();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    // 板块列表自带兜底，先拿它：即使用户接口失败，板块区也照常显示。
    final tags = await _loadHiddenTags();
    try {
      final result = await ForumService.instance.getIgnoredUsers(limit: 50);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _hiddenTags
          ..clear()
          ..addAll(tags);
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hiddenTags
          ..clear()
          ..addAll(tags);
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// 已隐藏的板块来自 `/api/tags` 的 subscription 字段。
  ///
  /// 这是一次附加请求：即使扩展没开、或接口暂时失败，也不该让整页报错，
  /// 所以单独兜底成空列表。
  Future<List<Tag>> _loadHiddenTags() async {
    try {
      final tags = await ForumService.instance.getTags();
      return tags.where((t) => t.isHiding).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final result = await ForumService.instance
          .getIgnoredUsers(offset: _items.length, limit: 50);
      if (!mounted) return;
      setState(() {
        _items.addAll(result.items);
        _hasMore = result.hasMore;
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _unignore(ForumUser user) async {
    if (_pending.contains(user.id)) return;
    final name = user.displayName.isNotEmpty
        ? user.displayName
        : (user.username.isNotEmpty ? user.username : '该用户');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('取消屏蔽'),
        content: Text('取消屏蔽后，将重新看到「$name」发布的帖子和回复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('取消屏蔽'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _pending.add(user.id));
    try {
      await context.read<AuthState>().setUserIgnored(user.id, false);
      if (!mounted) return;
      setState(() {
        _items.removeWhere((u) => u.id == user.id);
        _pending.remove(user.id);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已取消屏蔽'), duration: Duration(seconds: 1)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _pending.remove(user.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('操作失败：$e')),
      );
    }
  }

  /// 取消隐藏某个板块：把关注设置退回「不关注」。
  Future<void> _unhideTag(Tag tag) async {
    final key = 'tag:${tag.id}';
    if (_pending.contains(key)) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('取消隐藏'),
        content: Text('取消后，「${tag.name}」的帖子会重新出现在「全部讨论」中。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('取消隐藏'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _pending.add(key));
    try {
      await ForumService.instance
          .setTagSubscription(tag.id, TagSubscription.none);
      if (!mounted) return;
      setState(() {
        _hiddenTags.removeWhere((t) => t.id == tag.id);
        _pending.remove(key);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已取消隐藏「${tag.name}」'),
          duration: const Duration(seconds: 1),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _pending.remove(key));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('操作失败：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('屏蔽列表')),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _items.isEmpty && _hiddenTags.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('加载失败，请检查网络'),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      );
    }
    if (_items.isEmpty && _hiddenTags.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Icon(Icons.block,
                size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            const Center(child: Text('还没有屏蔽任何用户或板块')),
            const SizedBox(height: 8),
            Center(
              child: Text(
                '用户：在主页右上角「屏蔽」即可加入\n板块：在板块页点「关注设置」，选「隐藏」',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 12,
                    height: 1.6,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }

    // 板块区在前、用户区在后，共用一个可滚动列表（用户区仍保留分页）。
    final rows = <Object>[
      if (_hiddenTags.isNotEmpty) const _SectionHeader('屏蔽的板块'),
      ..._hiddenTags,
      if (_items.isNotEmpty) const _SectionHeader('屏蔽的用户'),
      ..._items,
      if (_hasMore) const _LoadMoreRow(),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: rows.length,
        separatorBuilder: (_, i) => rows[i + 1] is _SectionHeader
            ? const SizedBox.shrink()
            : const Divider(height: 1, indent: 16),
        itemBuilder: (context, i) {
          final row = rows[i];
          if (row is _SectionHeader) return _sectionHeader(row.title);
          if (row is Tag) return _tagTile(row);
          if (row is ForumUser) return _userTile(row);
          return _loadMoreRow();
        },
      ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }

  Widget _tagTile(Tag tag) {
    final scheme = Theme.of(context).colorScheme;
    final parsed = Tag.parseColor(tag.color);
    final tint = parsed != null ? Color(parsed) : scheme.primary;
    final busy = _pending.contains('tag:${tag.id}');

    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: tint.withOpacity(0.16),
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(Icons.visibility_off_rounded, size: 20, color: tint),
      ),
      title: Text(tag.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: const Text(
        '该板块的帖子不会出现在「全部讨论」',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : OutlinedButton(
              onPressed: () => _unhideTag(tag),
              child: const Text('取消隐藏'),
            ),
    );
  }

  Widget _userTile(ForumUser user) {
    final busy = _pending.contains(user.id);
    return ListTile(
      leading: UserAvatar(user: user, radius: 20),
      title: Text(
        user.displayName.isNotEmpty
            ? user.displayName
            : (user.username.isNotEmpty ? user.username : '用户'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: user.username.isNotEmpty
          ? Text('@${user.username}',
              maxLines: 1, overflow: TextOverflow.ellipsis)
          : null,
      trailing: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : OutlinedButton(
              onPressed: () => _unignore(user),
              child: const Text('取消屏蔽'),
            ),
    );
  }

  Widget _loadMoreRow() {
    return const Padding(
      padding: EdgeInsets.all(16),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

/// 列表里的分区标题（板块 / 用户）。
class _SectionHeader {
  const _SectionHeader(this.title);

  final String title;
}

/// 用户分页的「加载中」占位行。
class _LoadMoreRow {
  const _LoadMoreRow();
}
