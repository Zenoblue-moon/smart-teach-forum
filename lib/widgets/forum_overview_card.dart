import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/services/forum_service.dart';
import '../features/profile/user_page.dart';
import 'user_avatar.dart';

/// 首页顶部的论坛概览卡片：在线用户、两处论坛统计、月活榜单、社区管理员。
///
/// 数据对应论坛网页首页顶部与侧边栏的四个 widget，一次请求拉取（管理员成员
/// 需登录、有权限才能拿到，拿不到时降级为只展示管理组名称）。
class ForumOverviewCard extends StatefulWidget {
  const ForumOverviewCard({Key? key}) : super(key: key);

  @override
  State<ForumOverviewCard> createState() => _ForumOverviewCardState();
}

class _ForumOverviewCardState extends State<ForumOverviewCard> {
  ForumOverview? _overview;
  List<StaffMember> _staffMembers = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final overview = await ForumService.instance.getForumOverview();
    if (!mounted) return;
    List<StaffMember> members = const [];
    final selected = _selectedGroupIds(overview);
    if (selected.isNotEmpty) {
      members = await ForumService.instance.getStaffMembers(selected);
    }
    if (!mounted) return;
    setState(() {
      _overview = overview;
      _staffMembers = members;
    });
  }

  /// 从概览里取管理组 id 串；概览拿不到时回退到常量。
  String _selectedGroupIds(ForumOverview? o) {
    // selectedGroups 在概览里没有单独存，这里直接由调用方二次拉取。
    // 为了复用，管理组定义已经在 overview.staffGroups 里，取它们的 id。
    final groups = o?.staffGroups ?? const <UserGroup>[];
    if (groups.isNotEmpty) {
      return groups.map((g) => g.id).join(',');
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final o = _overview;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline.withOpacity(0.35)),
        boxShadow: [
          BoxShadow(
            color: scheme.onSurface.withOpacity(0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: o == null
          ? const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildOnline(scheme, o),
                const _SectionDivider(),
                _buildStats(scheme, o),
                if (o.topPosters.isNotEmpty) ...[
                  const _SectionDivider(),
                  _buildTopPosters(scheme, o),
                ],
                if (_staffMembers.isNotEmpty || o.staffGroups.isNotEmpty) ...[
                  const _SectionDivider(),
                  _buildStaff(scheme, o),
                ],
              ],
            ),
    );
  }

  // ---------------------------------------------------------------------
  // 在线用户
  // ---------------------------------------------------------------------

  Widget _buildOnline(ColorScheme scheme, ForumOverview o) {
    final users = o.onlineUsers;
    return _section(
      scheme,
      icon: Icons.wifi_tethering,
      title: '在线用户',
      trailing: Text(
        '${o.totalOnlineUsers} 人在线',
        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
      ),
      child: users.isEmpty
          ? Text('暂无在线用户',
              style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant))
          : SizedBox(
              height: 40,
              child: Row(
                children: [
                  SizedBox(
                    width: (users.length * 26 + 8).clamp(0, 260).toDouble(),
                    child: Stack(
                      children: [
                        for (var i = 0; i < users.length && i < 10; i++)
                          Positioned(
                            left: i * 26,
                            child: _avatarTap(users[i], radius: 18),
                          ),
                      ],
                    ),
                  ),
                  if (o.totalOnlineUsers > users.length) ...[
                    const SizedBox(width: 6),
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.primary.withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '+${o.totalOnlineUsers - users.length}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: scheme.primary,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  // ---------------------------------------------------------------------
  // 两处论坛统计
  // ---------------------------------------------------------------------

  Widget _buildStats(ColorScheme scheme, ForumOverview o) {
    return _section(
      scheme,
      icon: Icons.bar_chart,
      title: '论坛统计',
      child: Column(
        children: [
          // 统计 A：afrux-forum-stats-widget（主题 / 用户 / 回复）
          Row(
            children: [
              for (var i = 0; i < o.stats.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _statItem(scheme, o.stats[i])),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // 统计 B：fof-forum-statistics-widget（帖子数 + 最新成员）
          Row(
            children: [
              Expanded(
                child: _statCell(
                  scheme,
                  icon: Icons.chat_bubble_outline,
                  value: _pretty(o.posts),
                  label: '帖子',
                ),
              ),
              Expanded(
                child: _statCell(
                  scheme,
                  icon: Icons.forum_outlined,
                  value: _pretty(o.discussions),
                  label: '主题',
                ),
              ),
              Expanded(
                child: _statCell(
                  scheme,
                  icon: Icons.person_add_alt_outlined,
                  value: o.lastUser?.displayName ?? '—',
                  label: '最新成员',
                  valueColor: scheme.primary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(ColorScheme scheme, ForumStat s) {
    return _statCell(
      scheme,
      icon: _statIcon(s.icon),
      value: s.prettyValue.isNotEmpty ? s.prettyValue : _pretty(s.value),
      label: s.label,
    );
  }

  Widget _statCell(
    ColorScheme scheme, {
    required IconData icon,
    required String value,
    required String label,
    Color? valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: valueColor ?? scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 月活榜单
  // ---------------------------------------------------------------------

  Widget _buildTopPosters(ColorScheme scheme, ForumOverview o) {
    final posters = o.topPosters.take(8).toList();
    return _section(
      scheme,
      icon: Icons.emoji_events_outlined,
      title: '月活榜单',
      child: SizedBox(
        height: 88,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: posters.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final p = posters[i];
            return _rankTile(
              scheme,
              rank: i + 1,
              user: p.user,
              subtitle: '${p.count} 帖',
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 社区管理员
  // ---------------------------------------------------------------------

  Widget _buildStaff(ColorScheme scheme, ForumOverview o) {
    final members = _staffMembers;
    if (members.isEmpty) {
      // 拿不到成员（游客/无权限）：只展示管理组名称，引导登录后查看。
      final names = o.staffGroups.map((g) => g.name).join('、');
      return _section(
        scheme,
        icon: Icons.shield_outlined,
        title: '社区管理员',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in o.staffGroups)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (g.color ?? scheme.primary).withOpacity(0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      g.name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: g.color ?? scheme.primary,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              names.isEmpty ? '—' : '登录后可见成员列表',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      );
    }

    return _section(
      scheme,
      icon: Icons.shield_outlined,
      title: '社区管理员',
      child: SizedBox(
        height: 88,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: members.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) {
            final m = members[i];
            return _rankTile(
              scheme,
              user: m.user,
              subtitle: m.group.name,
              subtitleColor: m.group.color,
            );
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // 通用小件
  // ---------------------------------------------------------------------

  Widget _section(
    ColorScheme scheme, {
    required IconData icon,
    required String title,
    Widget? trailing,
    required Widget child,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: scheme.primary),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            if (trailing != null) trailing,
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }

  Widget _avatarTap(ForumUser user, {double radius = 20}) {
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => UserPage(user: user)),
      ),
      child: UserAvatar(user: user, radius: radius, showGroupBadge: true),
    );
  }

  Widget _rankTile(
    ColorScheme scheme, {
    int? rank,
    required ForumUser user,
    required String subtitle,
    Color? subtitleColor,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => UserPage(user: user)),
      ),
      child: Container(
        width: 78,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: BoxDecoration(
          color: scheme.onSurface.withOpacity(0.04),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                UserAvatar(user: user, radius: 17, showGroupBadge: false),
                if (rank != null)
                  Positioned(
                    left: -6,
                    top: -6,
                    child: Container(
                      width: 18,
                      height: 18,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: rank <= 3
                            ? const Color(0xFFF59E0B)
                            : scheme.onSurfaceVariant,
                        shape: BoxShape.circle,
                        border: Border.all(color: scheme.surface, width: 1.2),
                      ),
                      child: Text(
                        '$rank',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              user.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: subtitleColor ?? scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _pretty(int n) {
    if (n >= 10000) return '${(n / 1000).toStringAsFixed(1)}K';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(2)}K';
    return '$n';
  }

  static IconData _statIcon(String fa) {
    if (fa.contains('users')) return Icons.people_alt_outlined;
    if (fa.contains('comment-dots')) return Icons.chat_bubble_outline;
    if (fa.contains('comments') || fa.contains('comment')) {
      return Icons.forum_outlined;
    }
    return Icons.bar_chart;
  }
}

class _SectionDivider extends StatelessWidget {
  const _SectionDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Divider(
        height: 1,
        color: Theme.of(context).colorScheme.outline.withOpacity(0.18),
      ),
    );
  }
}
