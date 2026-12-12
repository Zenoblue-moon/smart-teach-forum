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
      appBar: AppBar(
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
      floatingActionButton: FloatingActionButton(
        tooltip: '发帖',
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ComposeDiscussionPage()),
        ),
        child: const Icon(Icons.edit),
      ),
      body: Column(
        children: [
          const CheckinBanner(),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                DiscussionList(
                    sort: '-createdAt', showTags: settings.showDiscussionTags),
                DiscussionList(
                    sort: '-commentCount', showTags: settings.showDiscussionTags),
                DiscussionList(
                    sort: '-lastPostedAt', showTags: settings.showDiscussionTags),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
