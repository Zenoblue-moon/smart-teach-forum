import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../widgets/discussion_list.dart';
import '../../widgets/tag_chip.dart';
import '../tags/tag_discussions_page.dart';
import 'user_search_list.dart';

/// 搜索页：关键词检索 + 最近搜索 + 热门板块。
///
/// 顶部固定显示人形图标和搜索图标：
/// - 点人形图标：按当前关键词搜索用户；
/// - 点搜索图标（或键盘回车）：按当前关键词搜索帖子。
/// 结果区不再提供「帖子 / 用户」切换标签，由点击的按钮直接决定。
/// 帖子搜索固定按「最近回复」排序、在「全部板块」内检索。
class SearchPage extends StatefulWidget {
  const SearchPage({Key? key, this.onBack}) : super(key: key);

  final VoidCallback? onBack;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  String _submitted = '';
  late Future<List<Tag>> _tagsFuture;

  /// 当前结果类型：true 为用户结果，false 为帖子结果。
  bool _usersMode = false;

  @override
  void initState() {
    super.initState();
    _tagsFuture = ForumService.instance.getTags();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// 搜索帖子（点搜索图标或键盘回车）。
  void _searchPosts() {
    final q = _controller.text.trim();
    if (q.isEmpty) return;
    setState(() {
      _usersMode = false;
      _submitted = q;
    });
    context.read<SettingsState>().addRecentSearch(q);
  }

  /// 搜索用户（点人头像图标）。
  void _searchUsers() {
    final q = _controller.text.trim();
    if (q.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先输入昵称或用户名，再点头像图标搜索用户')),
      );
      return;
    }
    setState(() {
      _usersMode = true;
      _submitted = q;
    });
    context.read<SettingsState>().addRecentSearch(q);
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();
    final recent = settings.recentSearches;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        leading:
            widget.onBack == null ? null : BackButton(onPressed: widget.onBack),
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: '搜索帖子、用户…',
            border: InputBorder.none,
          ),
          onSubmitted: (_) => _searchPosts(),
        ),
        actions: [
          IconButton(
            tooltip: '搜索用户',
            onPressed: _searchUsers,
            icon: Icon(
              _usersMode ? Icons.account_circle : Icons.account_circle_outlined,
              color: _usersMode ? scheme.primary : null,
            ),
          ),
          IconButton(
            tooltip: '搜索帖子',
            icon: const Icon(Icons.search),
            onPressed: _searchPosts,
          ),
        ],
      ),
      body: _submitted.isEmpty
          ? _buildSuggestions(context, recent)
          : (_usersMode
              ? UserSearchList(
                  key: ValueKey('users|$_submitted'),
                  query: _submitted,
                )
              : Column(
                  children: [
                    _buildFilterBar(),
                    const Divider(height: 1),
                    Expanded(
                      child: DiscussionList(
                        key: ValueKey('posts|$_submitted'),
                        query: _submitted,
                        sort: '-lastPostedAt',
                      ),
                    ),
                  ],
                )),
    );
  }

  /// 帖子搜索固定为「最近回复」排序与「全部板块」范围。
  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          _staticFilterPill(icon: Icons.sort, label: '最近回复'),
          const SizedBox(width: 8),
          _staticFilterPill(icon: Icons.filter_list, label: '全部板块'),
        ],
      ),
    );
  }

  Widget _staticFilterPill({required IconData icon, required String label}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.onSurface.withOpacity(0.04),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: scheme.onSurface.withOpacity(0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: scheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontSize: 13, color: scheme.onSurface),
          ),
        ],
      ),
    );
  }

  Widget _buildSuggestions(BuildContext context, List<String> recent) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (recent.isNotEmpty) ...[
          Row(
            children: [
              const Text('最近搜索', style: TextStyle(fontWeight: FontWeight.w600)),
              const Spacer(),
              TextButton(
                onPressed: () =>
                    context.read<SettingsState>().clearRecentSearches(),
                child: const Text('清空'),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final q in recent)
                ActionChip(
                  label: Text(q),
                  onPressed: () {
                    _controller.text = q;
                    _searchPosts();
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),
        ],
        const Text('热门板块', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        FutureBuilder<List<Tag>>(
          future: _tagsFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.data == null) return const SizedBox.shrink();
            final parents = snapshot.data!.where((t) => !t.isChild).toList();
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in parents)
                  TagChip(
                    tag: p,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => TagDiscussionsPage(tag: p)),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
