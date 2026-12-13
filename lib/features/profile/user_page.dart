import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/follow_level.dart';
import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../core/services/image_cache.dart';
import '../../core/user_group_cache.dart';
import '../../core/utils.dart';
import '../../widgets/discussion_list.dart';
import '../../widgets/post_list.dart';
import '../../widgets/user_avatar.dart';
import '../../widgets/user_group_badge.dart';
import 'ignored_users_page.dart';

/// 用户主页：背景图 + 信息 + 分类标签（回复/主题/徽章/投票/被提及 + Feed）。
class UserPage extends StatefulWidget {
  const UserPage({Key? key, required this.user, this.initialTab = 0})
      : super(key: key);

  final ForumUser user;

  /// 初始选中的标签：0 回复 / 1 主题 / 2 徽章 / 3 投票 / 4 被提及。
  final int initialTab;

  @override
  State<UserPage> createState() => _UserPageState();
}

class _UserPageState extends State<UserPage>
    with SingleTickerProviderStateMixin {
  late ForumUser _user;
  late TabController _tab;

  /// 关注级别的本地覆盖：点完立即变，不必整页重拉。
  FollowLevel? _followOverride;
  bool _followBusy = false;

  @override
  void initState() {
    super.initState();
    _user = widget.user;
    _tab = TabController(
      length: 5,
      vsync: this,
      initialIndex: widget.initialTab.clamp(0, 4),
    );
    _loadFullUser();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  /// 列表页带入的用户对象通常只有昵称/头像，这里补拉完整统计字段。
  Future<void> _loadFullUser() async {
    if (widget.user.id.isEmpty) return;
    final full = await ForumService.instance.getUser(widget.user.id);
    if (full == null) return;
    // 把组信息写进全局缓存，帖子列表里的头像框才能和主页一致。
    UserGroupCache.instance.remember(full);
    if (mounted) setState(() => _user = full);
  }

  String get _rssFeed => '${AppConfig.baseUrl}/rss/u/${_user.username}/posts';
  String get _atomFeed => '${AppConfig.baseUrl}/atom/u/${_user.username}/posts';

  void _showFeedSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text('Feed 订阅链接',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            ListTile(
              leading: const Icon(Icons.rss_feed),
              title: const Text('RSS'),
              subtitle:
                  Text(_rssFeed, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.copy),
                onPressed: () => _copy(ctx, _rssFeed),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.rss_feed),
              title: const Text('Atom'),
              subtitle:
                  Text(_atomFeed, maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: IconButton(
                icon: const Icon(Icons.copy),
                onPressed: () => _copy(ctx, _atomFeed),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _copy(BuildContext ctx, String text) {
    Clipboard.setData(ClipboardData(text: text));
    Navigator.pop(ctx);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('链接已复制'), duration: Duration(seconds: 1)),
    );
  }

  FollowLevel get _followLevel => _followOverride ?? _user.followLevel;

  /// 去重后的身份组。
  ///
  /// 站点会把同一身份同时挂在多个组上（例如「站长」既是一个组，又由 staff
  /// badge 再标一次），直接遍历会出现两个一模一样的「站长」胶囊。这里按组
  /// 名去重，徽章区与名字区共用同一份结果。
  List<UserGroup> get _identityGroups {
    final seen = <String>{};
    final out = <UserGroup>[];
    for (final g in _user.groups) {
      if (g.name.isEmpty || !seen.add(g.name)) continue;
      out.add(g);
    }
    return out;
  }

  /// 弹出关注级别选择（与网页端 ianm/follow-users 三档一致）。
  Future<void> _pickFollowLevel() async {
    final auth = context.read<AuthState>();
    if (!auth.isLoggedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('登录后才能关注')),
      );
      return;
    }
    if (_followBusy) return;
    final current = _followLevel;
    final picked = await showModalBottomSheet<FollowLevel>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                // 顶部留白拉大，标题「关注 xxx」不再顶死面板上边缘，
                // 与下方选项的留白对称，给标题呼吸空间。
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Text(
                  '关注 ${_user.displayName}',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              for (final level in FollowLevel.values)
                ListTile(
                  leading: Icon(
                    level.icon,
                    color: level == current ? scheme.primary : null,
                  ),
                  title: Text(
                    level.label,
                    style: TextStyle(
                      fontWeight:
                          level == current ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  subtitle: Text(level.description),
                  trailing: level == current
                      ? Icon(Icons.check_rounded, color: scheme.primary)
                      : null,
                  onTap: () => Navigator.pop(ctx, level),
                ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
    if (picked == null || picked == current) return;
    await _setFollow(picked);
  }

  Future<void> _setFollow(FollowLevel level) async {
    setState(() => _followBusy = true);
    try {
      await ForumService.instance.setFollowUser(_user.id, level);
      if (!mounted) return;
      setState(() {
        _followOverride = level;
        _followBusy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _followBusy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('操作失败：$e')),
      );
    }
  }

  Future<void> _toggleIgnore(ForumUser u, bool currentlyIgnored) async {
    final auth = context.read<AuthState>();
    if (u.id.isEmpty) return;

    if (!currentlyIgnored) {
      final name =
          u.displayName.isNotEmpty ? u.displayName : (u.username.isNotEmpty ? u.username : '该用户');
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('屏蔽此用户？'),
          content: Text('屏蔽后将不再看到「$name」发布的帖子和回复。'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消')),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('屏蔽')),
          ],
        ),
      );
      if (ok != true) return;
    }

    try {
      await auth.setUserIgnored(u.id, !currentlyIgnored);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(currentlyIgnored ? '已取消屏蔽' : '已屏蔽')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('操作失败：$e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = _user;
    final auth = context.watch<AuthState>();
    final username = u.username.isNotEmpty ? u.username : u.slug;
    final title = u.displayName.isNotEmpty
        ? u.displayName
        : (username.isEmpty ? '用户' : username);
    final scheme = Theme.of(context).colorScheme;
    final ignored = auth.isIgnored(u.id);
    final isSelf = auth.isLoggedIn &&
        auth.userId != null &&
        auth.userId!.isNotEmpty &&
        auth.userId == u.id;

    return Scaffold(
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverOverlapAbsorber(
              handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              sliver: SliverAppBar(
                pinned: true,
                expandedHeight: 440,
                elevation: innerBoxIsScrolled ? 4 : 0,
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                title: AnimatedOpacity(
                  opacity: innerBoxIsScrolled ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                actions: [
                  if (isSelf)
                    IconButton(
                      icon: const Icon(Icons.block),
                      tooltip: '屏蔽列表',
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                            builder: (_) => const IgnoredUsersPage()),
                      ),
                    ),
                  if (u.canBeIgnored)
                    IconButton(
                      icon: Icon(
                        ignored ? Icons.person_add_alt_1 : Icons.block,
                        color: scheme.onPrimary,
                      ),
                      tooltip: ignored ? '取消屏蔽' : '屏蔽此用户',
                      onPressed: () => _toggleIgnore(u, ignored),
                    ),
                  IconButton(
                    icon: const Icon(Icons.rss_feed),
                    tooltip: 'Feed 订阅链接',
                    onPressed: _showFeedSheet,
                  ),
                ],
                // 上滑折叠封面时，背景视差收起（跟随滚动减小高度）并逐渐
                // 模糊、压一层主色，标题与 Tab 才不会压在花花绿绿的截图上。
                // FlexibleSpaceBar(parallax) 让背景跟着折叠上移，而不是固定
                // 钉在原处；模糊用 ImageFiltered 作用在背景自身，与
                // NestedScrollView 的绘制顺序无关。
                flexibleSpace: FlexibleSpaceBar(
                  collapseMode: CollapseMode.parallax,
                  background: LayoutBuilder(
                    builder: (context, constraints) {
                      final topPad = MediaQuery.of(context).padding.top;
                      final collapsed =
                          topPad + kToolbarHeight + kTextTabBarHeight;
                      final span = 440.0 - collapsed;
                      final p = span <= 0
                          ? 1.0
                          : ((440.0 - constraints.maxHeight) / span)
                              .clamp(0.0, 1.0);
                      // 前半段保持封面清晰，后半段才开始糊，避免刚滑就糊掉。
                      final t = ((p - 0.55) / 0.45).clamp(0.0, 1.0);
                      final sigma = 22 * Curves.easeInCubic.transform(t);
                      final background = _buildHeaderBackground(u);
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          if (sigma > 0.05)
                            ImageFiltered(
                              imageFilter: ImageFilter.blur(
                                sigmaX: sigma,
                                sigmaY: sigma,
                                tileMode: TileMode.mirror,
                              ),
                              child: background,
                            )
                          else
                            background,
                          if (t > 0)
                            ColoredBox(
                              color: scheme.primary.withOpacity(0.72 * t),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                bottom: TabBar(
                  controller: _tab,
                  isScrollable: true,
                  // 对齐网页端：第一个 tab 紧贴头像左边缘（约 16px），
                  // 右侧留出等量空白，不再额外往右偏。
                  padding: const EdgeInsets.only(left: 4, right: 4),
                  labelPadding:
                      const EdgeInsets.symmetric(horizontal: 16),
                  labelColor: scheme.onPrimary,
                  unselectedLabelColor: scheme.onPrimary.withOpacity(0.7),
                  indicatorColor: scheme.onPrimary,
                  tabs: const [
                    Tab(text: '回复'),
                    Tab(text: '主题'),
                    Tab(text: '徽章'),
                    Tab(text: '投票'),
                    Tab(text: '被提及'),
                  ],
                ),
              ),
            ),
          ];
        },
        body: TabBarView(
          controller: _tab,
          children: [
            Builder(
              builder: (context) => PostList(
                author: username,
                commentsOnly: true,
                overlapHandle:
                    NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              ),
            ),
            Builder(
              builder: (context) => DiscussionList(
                author: username,
                sort: '-createdAt',
                overlapHandle:
                    NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              ),
            ),
            Builder(
              builder: (context) => _BadgesTab(
                userId: u.id,
                overlapHandle:
                    NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              ),
            ),
            Builder(
              builder: (context) => PostList(
                votedUserId: u.id,
                overlapHandle:
                    NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              ),
            ),
            Builder(
              builder: (context) => PostList(
                mentionedUserId: u.id,
                overlapHandle:
                    NestedScrollView.sliverOverlapAbsorberHandleFor(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 可折叠的头部背景：封面 + 简介信息（上滑时整体收起，给栏目让出空间）。
  Widget _buildHeaderBackground(ForumUser u) {
    final scheme = Theme.of(context).colorScheme;
    final auth = context.watch<AuthState>();
    final isSelf = auth.isLoggedIn &&
        auth.userId != null &&
        auth.userId!.isNotEmpty &&
        auth.userId == u.id;
    final cover = resolveAssetUrl(u.cover);

    return ColoredBox(
      color: scheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                cover.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: cover,
                        cacheManager: AppImageCache.manager,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => _coverPlaceholder(scheme),
                        errorWidget: (_, __, ___) => _coverPlaceholder(scheme),
                      )
                    : _coverPlaceholder(scheme),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withOpacity(0.40),
                        Colors.transparent,
                        Colors.black.withOpacity(0.50),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  // 没有徽章等附加信息时，右侧文字块会比头像矮；居中后
                  // 姓名自然下移到头像中线，不再在下方留出一块空白。
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    UserAvatar(user: u, radius: 26),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  u.displayName.isNotEmpty
                                      ? u.displayName
                                      : (u.username.isNotEmpty
                                          ? u.username
                                          : '用户'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 19,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                              // 身份图标已经画在头像右下角（全局统一），
                              // 名字右侧不再重复一遍。
                            ],
                          ),
                          if (u.username.isNotEmpty &&
                              u.username != u.displayName) ...[
                            const SizedBox(height: 2),
                            Text('@${u.username}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 13, color: Colors.grey)),
                          ],
                          if (_identityGroups.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final g in _identityGroups)
                                  UserGroupChip(group: g),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!isSelf && u.canBeFollowed) ...[
                      const SizedBox(width: 8),
                      _followButton(),
                    ],
                  ],
                ),
                if (u.statusText != null && u.statusText!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      if (u.statusEmoji != null &&
                          u.statusEmoji!.isNotEmpty) ...[
                        Text(u.statusEmoji!),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          u.statusText!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 13, color: scheme.onSurfaceVariant),
                        ),
                      ),
                    ],
                  ),
                ],
                if (u.bio != null && u.bio!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(u.bio!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.4)),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    _stat(u.discussionCount, '主题'),
                    _stat(u.commentCount, '回复'),
                    _stat(u.points ?? 0, '积分'),
                    _stat(u.money, '金钱'),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _meta('关注 ${u.followingCount}'),
                    const SizedBox(width: 16),
                    _meta('粉丝 ${u.followerCount}'),
                    const SizedBox(width: 16),
                    if (u.joinTime != null)
                      Expanded(
                          child: _meta('加入于 ${formatDateTime(u.joinTime)}')),
                  ],
                ),
              ],
            ),
          ),
          // 为底部 TabBar 预留高度，避免简介信息与标签栏重叠。
          const SizedBox(height: kTextTabBarHeight),
        ],
      ),
    );
  }

  Widget _followButton() {
    final scheme = Theme.of(context).colorScheme;
    final level = _followLevel;
    final active = level != FollowLevel.unfollow;
    final label = level == FollowLevel.follow
        ? '已关注'
        : level == FollowLevel.lurk
            ? '默默关注'
            : '关注';
    // 关注按钮只留文字，和网页端一致；忙时依然显示小转圈。
    final child = _followBusy
        ? SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: active ? scheme.onSurfaceVariant : scheme.onPrimary,
            ),
          )
        : Text(
            label,
            style: const TextStyle(
                fontSize: 12.5, fontWeight: FontWeight.w600),
          );

    // 点按钮不是直接切换，而是弹出和网页端一致的三档选择。
    return SizedBox(
      height: 30,
      child: active
          ? OutlinedButton(
              onPressed: _followBusy ? null : _pickFollowLevel,
              style: OutlinedButton.styleFrom(
                primary: scheme.onSurfaceVariant,
                side: BorderSide(color: scheme.outline.withOpacity(0.45)),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: child,
            )
          : ElevatedButton(
              onPressed: _followBusy ? null : _pickFollowLevel,
              style: ElevatedButton.styleFrom(
                primary: scheme.primary,
                onPrimary: scheme.onPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: child,
            ),
    );
  }

  Widget _coverPlaceholder(ColorScheme scheme) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [scheme.primary, scheme.secondary],
        ),
      ),
    );
  }

  Widget _stat(int value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text('$value',
              style:
                  const TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _meta(String text) {
    return Text(text, style: const TextStyle(fontSize: 12, color: Colors.grey));
  }
}

/// 徽章标签页。
class _BadgesTab extends StatefulWidget {
  const _BadgesTab({required this.userId, this.overlapHandle});

  final String userId;
  final SliverOverlapAbsorberHandle? overlapHandle;

  @override
  State<_BadgesTab> createState() => _BadgesTabState();
}

class _BadgesTabState extends State<_BadgesTab>
    with AutomaticKeepAliveClientMixin {
  List<UserBadge> _badges = const [];
  bool _loading = true;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final list = await ForumService.instance.getUserBadges(widget.userId);
    if (!mounted) return;
    setState(() {
      _badges = list;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_badges.isEmpty) {
      final handle = widget.overlapHandle;
      const emptyChildren = [
        SizedBox(height: 120),
        Icon(Icons.military_tech_outlined, size: 56, color: Colors.grey),
        SizedBox(height: 12),
        Center(child: Text('暂无徽章')),
      ];
      return RefreshIndicator(
        onRefresh: _load,
        child: handle == null
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: emptyChildren,
              )
            : CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  SliverOverlapInjector(handle: handle),
                  SliverToBoxAdapter(
                    child: Column(children: emptyChildren),
                  ),
                ],
              ),
      );
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: _badgesList(),
    );
  }

  Widget _badgesList() {
    final handle = widget.overlapHandle;
    if (handle == null) {
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(vertical: 12),
        itemCount: _badges.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, i) => _BadgeTile(badge: _badges[i]),
      );
    }
    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverOverlapInjector(handle: handle),
        SliverPadding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, i) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _BadgeTile(badge: _badges[i]),
              ),
              childCount: _badges.length,
            ),
          ),
        ),
      ],
    );
  }
}

class _BadgeTile extends StatelessWidget {
  const _BadgeTile({required this.badge});

  final UserBadge badge;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bgColor = Tag.parseColor(badge.backgroundColor);
    final iconColor = Tag.parseColor(badge.iconColor);
    final labelColor = Tag.parseColor(badge.labelColor);
    final img = badge.image;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: bgColor != null
              ? Color(bgColor).withOpacity(0.16)
              : scheme.primary.withOpacity(0.10),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bgColor != null
                    ? Color(bgColor).withOpacity(0.2)
                    : scheme.primary.withOpacity(0.15),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: img != null && img.isNotEmpty
                  ? ClipOval(
                      child: CachedNetworkImage(
                        imageUrl: resolveAssetUrl(img),
                        cacheManager: AppImageCache.manager,
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                      ),
                    )
                  : Icon(
                      Icons.military_tech,
                      color:
                          iconColor != null ? Color(iconColor) : scheme.primary,
                      size: 24,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    badge.name,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: labelColor != null ? Color(labelColor) : null,
                    ),
                  ),
                  if (badge.description.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      badge.description,
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
