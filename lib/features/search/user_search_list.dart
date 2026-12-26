import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/logger.dart';
import '../../core/models.dart';
import '../../core/services/forum_service.dart';
import '../../widgets/user_avatar.dart';
import '../profile/user_page.dart';

/// 用户搜索结果列表：头像 + 昵称 + 用户名，点击进入用户主页。
///
/// 与讨论列表一样支持下拉刷新和滚动分页。
class UserSearchList extends StatefulWidget {
  const UserSearchList({Key? key, required this.query}) : super(key: key);

  final String query;

  @override
  State<UserSearchList> createState() => _UserSearchListState();
}

class _UserSearchListState extends State<UserSearchList>
    with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 20;

  final List<ForumUser> _items = [];
  final ScrollController _scroll = ScrollController();
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  String? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _load();
  }

  @override
  void dispose() {
    _scroll.removeListener(_onScroll);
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
      final result = await ForumService.instance
          .searchUsers(widget.query, offset: 0, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _hasMore = result.hasMore;
        _loading = false;
      });
    } catch (e, s) {
      AppLogger.instance.swallow('user_search_list', '_load', e, s);
      if (!mounted) return;
      setState(() {
        _error = _errorMessage(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore) return;
    setState(() => _loadingMore = true);
    try {
      final result = await ForumService.instance
          .searchUsers(widget.query, offset: _items.length, limit: _pageSize);
      if (!mounted) return;
      setState(() {
        _items.addAll(result.items);
        _hasMore = result.hasMore;
        _loadingMore = false;
      });
    } catch (e, s) {
      AppLogger.instance.swallow('user_search_list', '_loadMore', e, s);
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  String _errorMessage(Object e) {
    if (e is ApiException && (e.statusCode == 401 || e.statusCode == 403)) {
      return '当前账号没有搜索用户的权限，请登录后重试';
    }
    return '用户搜索失败：$e';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2.5),
      );
    }
    if (_error != null && _items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline,
                  size: 40, color: Theme.of(context).colorScheme.error),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('重试'),
              ),
            ],
          ),
        ),
      );
    }
    if (_items.isEmpty) {
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            const SizedBox(height: 120),
            Icon(Icons.person_search_outlined,
                size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            const Center(child: Text('没有找到相关用户')),
            const SizedBox(height: 6),
            Center(
              child: Text(
                '试试用户名或昵称的其他关键词',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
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
          return _UserResultTile(user: user);
        },
      ),
    );
  }
}

class _UserResultTile extends StatelessWidget {
  const _UserResultTile({Key? key, required this.user}) : super(key: key);

  final ForumUser user;

  String get _name {
    if (user.displayName.isNotEmpty) return user.displayName;
    if (user.username.isNotEmpty) return user.username;
    return '用户';
  }

  String get _subtitle {
    final handle = user.username.isNotEmpty ? '@${user.username}' : '';
    final bio = (user.bio ?? '').trim();
    if (handle.isEmpty) return bio;
    if (bio.isEmpty) return handle;
    return '$handle · $bio';
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _subtitle;
    return ListTile(
      leading: UserAvatar(user: user, radius: 22),
      title: Text(
        _name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => UserPage(user: user)),
      ),
    );
  }
}
