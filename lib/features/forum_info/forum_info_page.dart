import 'package:flutter/material.dart';

import '../../widgets/forum_overview_card.dart';

/// 论坛信息二级页面：承载原首页顶部的论坛概览（在线用户、两处统计、
/// 月活榜单、社区管理员）。入口放在首页轮播的「论坛信息」卡片里。
class ForumInfoPage extends StatelessWidget {
  const ForumInfoPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('论坛信息')),
      body: const SingleChildScrollView(
        child: ForumOverviewCard(),
      ),
    );
  }
}
