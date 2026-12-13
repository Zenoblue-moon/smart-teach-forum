import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/services/app_state.dart';
import '../../widgets/checkin_banner.dart';
import '../../widgets/discussion_list.dart';
import '../../widgets/forum_overview_card.dart';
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
    // 签到横幅挂在每个 Tab 列表的顶部，而不是塞进 NestedScrollView 的头部：
    // 头部里的固定标题栏滚动量为 0，紧跟其后的 sliver 会被布局到 0 位置，
    // 横幅就压到标题栏上了（v1.8.1 的位置异常）。放进列表后它既能跟着内容
    // 上滑，也只会被标题栏盖住。
    final banner =
        settings.showCheckinBanner ? const CheckinBanner() : null;
    return Scaffold(
      // 标题栏与三个 Tab 固定在顶部：往下翻时只有列表（含顶部横幅）向上
      // 滚走，不再是整段头部折叠。NestedScrollView 让三个 Tab 共用同一段
      // 固定头部，切换 Tab 时位置不会跳。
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
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _tab((handle) => DiscussionList(
                  sort: '-createdAt',
                  showTags: settings.showDiscussionTags,
                  overlapHandle: handle,
                  // 论坛概览只挂在「最新」Tab：概览数据要发网络请求，
                  // 三个 Tab 各挂一份会重复请求三次。
                  header: _withOverview(banner),
                )),
            _tab((handle) => DiscussionList(
                  sort: '-commentCount',
                  showTags: settings.showDiscussionTags,
                  overlapHandle: handle,
                  header: banner,
                )),
            _tab((handle) => DiscussionList(
                  sort: '-lastPostedAt',
                  showTags: settings.showDiscussionTags,
                  overlapHandle: handle,
                  header: banner,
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

  /// 签到横幅（可选）+ 论坛概览卡片组合成列表顶部内容。
  Widget? _withOverview(Widget? banner) {
    if (banner == null) return const ForumOverviewCard();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [banner, const ForumOverviewCard()],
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
