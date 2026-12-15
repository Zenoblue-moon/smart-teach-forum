import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../widgets/user_avatar.dart';
import '../../core/logger.dart';

/// 我的屏蔽列表：查看已屏蔽用户并取消屏蔽（fof/ignore-users）。
class IgnoredUsersPage extends StatefulWidget {
  const IgnoredUsersPage({Key? key}) : super(key: key);

  @override
  State<IgnoredUsersPage> createState() => _IgnoredUsersPageState();
}

class _IgnoredUsersPageState extends State<IgnoredUsersPage> {
  final List<ForumUser> _items = [];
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
    try {
      final result = await ForumService.instance.getIgnoredUsers(limit: 50);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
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
    } catch (e, s) {
      AppLogger.instance.swallow('ignored_users_page', '_loadMore', e, s);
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
    if (_error != null && _items.isEmpty) {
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
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 140),
            Icon(Icons.block,
                size: 56, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            const Center(child: Text('还没有屏蔽任何用户')),
            const SizedBox(height: 6),
            Center(
              child: Text(
                '在用户主页点击右上角「屏蔽」即可加入',
                style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.separated(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: _items.length + (_hasMore ? 1 : 0),
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, i) {
          if (i >= _items.length) {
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
          final user = _items[i];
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
        },
      ),
    );
  }
}
