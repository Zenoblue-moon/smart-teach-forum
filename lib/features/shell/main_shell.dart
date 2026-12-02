import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/app_state.dart';
import '../../core/services/update_checker.dart';
import '../home/home_page.dart';
import '../notifications/notifications_page.dart';
import '../profile/profile_page.dart';
import '../tags/tags_page.dart';

/// 应用主框架：底部导航 + 各功能页。
class MainShell extends StatefulWidget {
  const MainShell({Key? key}) : super(key: key);

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;

  static const _pages = [
    HomePage(),
    TagsPage(),
    NotificationsPage(),
    ProfilePage(),
  ];

  @override
  void initState() {
    super.initState();
    _maybeAutoCheckUpdate();
    _loadIgnoredUsers();
    _syncPredictiveBack();
  }

  /// 启动后把持久化的「预测式返回」开关同步到原生（Android 13+）。
  Future<void> _syncPredictiveBack() async {
    await context.read<SettingsState>().syncPredictiveBackToNative();
  }

  /// 启动时同步服务端的屏蔽用户列表（用于全局列表隐藏被屏蔽内容）。
  Future<void> _loadIgnoredUsers() async {
    final auth = context.read<AuthState>();
    if (!auth.isLoggedIn) return;
    try {
      await auth.loadIgnoredUsers();
    } catch (_) {
      // 忽略：列表为空也不影响正常使用。
    }
  }

  /// 启动时静默检查更新（开关由「设置 -> 更新 -> 自动检查更新」控制）。
  Future<void> _maybeAutoCheckUpdate() async {
    final settings = context.read<SettingsState>();
    if (!settings.autoCheckUpdate) return;
    // 稍作延迟，避免与首屏数据加载争抢网络。
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted) return;
    final result = await UpdateChecker.check();
    if (!mounted || result == null || !result.hasUpdate) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('发现新版本 ${result.latestVersion}'),
        action: SnackBarAction(
          label: '查看',
          onPressed: () => _openUrl(result.releaseUrl),
        ),
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // 打开失败时忽略。
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          if (i != _index && context.read<SettingsState>().hapticsEnabled) {
            HapticFeedback.selectionClick();
          }
          setState(() => _index = i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: '首页',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view),
            label: '板块',
          ),
          NavigationDestination(
            icon: Icon(Icons.notifications_outlined),
            selectedIcon: Icon(Icons.notifications),
            label: '通知',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}
