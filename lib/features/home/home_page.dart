import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/app_state.dart';
import '../../widgets/checkin_banner.dart';
import '../../widgets/discussion_list.dart';
import '../checkin/checkin_sheet.dart';
import '../compose/compose_discussion_page.dart';
import '../discussion/super_sticky_page.dart';
import '../search/search_page.dart';

/// 首页：最新 / 最热 / 最近回复 讨论流。
class HomePage extends StatefulWidget {
  const HomePage({Key? key}) : super(key: key);

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();
    return Scaffold(
      // 标题栏与三个 Tab 固定，签到横幅夹在中间：往下翻时横幅跟着内容滚走，
      // 不再永久占着首屏。NestedScrollView 让三个 Tab 共用同一段头部折叠，
      // 切换 Tab 时位置不会跳。
      body: NestedScrollView(
        headerSliverBuilder: (context, innerScrolled) => [
          SliverOverlapAbsorber(
            handle: NestedScrollView.sliverOverlapAbsorberHandleFor(context),
            sliver: SliverAppBar(
              pinned: true,
              title: const Text('智教联盟论坛'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.push_pin_outlined),
                  tooltip: '超级置顶',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SuperStickyPage()),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.event_available_outlined),
                  tooltip: '签到',
                  onPressed: () => showCheckinSheet(context),
                ),
                IconButton(
                  icon: const Icon(Icons.search),
                  tooltip: '搜索',
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SearchPage()),
                  ),
                ),
              ],
              bottom: TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(text: '最新'),
                  Tab(text: '最热'),
                  Tab(text: '最近回复'),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: CheckinBanner()),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _tab((handle) => DiscussionList(
                  sort: '-createdAt',
                  showTags: settings.showDiscussionTags,
                  overlapHandle: handle,
                )),
            _tab((handle) => DiscussionList(
                  sort: '-commentCount',
                  showTags: settings.showDiscussionTags,
                  overlapHandle: handle,
                )),
            _tab((handle) => DiscussionList(
                  sort: '-lastPostedAt',
                  showTags: settings.showDiscussionTags,
                  overlapHandle: handle,
                )),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        tooltip: '发帖',
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ComposeDiscussionPage()),
        ),
        child: const Icon(Icons.edit),
      ),
    );
  }

  /// TabBarView 的每个子页都要拿到折叠头部的重叠量，否则列表首条会被
  /// 固定的标题栏盖住。
  Widget _tab(Widget Function(SliverOverlapAbsorberHandle) build) {
    return Builder(
      builder: (context) => build(
        NestedScrollView.sliverOverlapAbsorberHandleFor(context),
      ),
    );
  }
}
