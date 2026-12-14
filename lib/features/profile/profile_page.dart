import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/card_prefs.dart';
import '../../core/config.dart';
import '../../core/haptics.dart';
import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../core/services/update_checker.dart';
import '../../core/theme_presets.dart';
import '../../widgets/user_avatar.dart';
import '../auth/web_login_page.dart';
import 'about_page.dart';
import 'account_security_page.dart';
import 'edit_profile_page.dart';
import 'ignored_users_page.dart';
import 'logs_page.dart';
import 'user_page.dart';
import '../../core/logger.dart';

/// 「我的」页：登录态、个人主页入口、账号与个性化设置。
class ProfilePage extends StatefulWidget {
  const ProfilePage({Key? key}) : super(key: key);

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  ForumUser? _me;

  @override
  void initState() {
    super.initState();
    _loadMe();
  }

  Future<void> _loadMe() async {
    final auth = context.read<AuthState>();
    if (!auth.isLoggedIn || auth.userId == null) return;
    final user = await ForumService.instance.getUser(auth.userId!);
    if (mounted) setState(() => _me = user);
  }

  /// 构建「我自己」的用户对象（_me 未加载完时用登录态兜底）。
  ForumUser _selfUser(AuthState auth) {
    if (_me != null) return _me!;
    final attrs = <String, dynamic>{
      'username': auth.username ?? '',
      'displayName': auth.displayName ?? auth.username ?? '',
      'avatarUrl': auth.avatarUrl ?? '',
    };
    return ForumUser.fromJson(<String, dynamic>{
      'id': auth.userId ?? '',
      'attributes': attrs,
    });
  }

  void _openSelf(int tab) {
    final auth = context.read<AuthState>();
    if (!auth.isLoggedIn) return;
    Navigator.of(context).push(
      MaterialPageRoute(
          builder: (_) => UserPage(user: _selfUser(auth), initialTab: tab)),
    );
  }

  void _openEditProfile(ForumUser me) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => EditProfilePage(user: me)))
        .then((_) => _loadMe());
  }

  void _openAccountSecurity(ForumUser me) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AccountSecurityPage(user: me)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: Theme(
        data: Theme.of(context).copyWith(
          // 设置卡片回到原版外观：圆角 12、无描边；左右留白交给列表本身，
          // 不再叠一层 margin（之前比原版窄了 32px）。
          cardTheme: Theme.of(context).cardTheme.copyWith(
                margin: const EdgeInsets.symmetric(vertical: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
        ),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (auth.isLoggedIn) ..._buildLoggedIn(auth) else ..._buildGuest(),
            const SizedBox(height: 8),
            _buildAppearanceCard(),
            const SizedBox(height: 8),
            _buildUpdateCard(),
            const SizedBox(height: 8),
            _buildAboutCard(),
            if (auth.isLoggedIn) ...[
              const SizedBox(height: 8),
              _buildAccountCard(auth),
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  leading: const Icon(Icons.logout, color: Colors.red),
                  title:
                      const Text('退出登录', style: TextStyle(color: Colors.red)),
                  onTap: () async {
                    await auth.logout();
                    setState(() => _me = null);
                  },
                ),
              ),
            ],
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildLoggedIn(AuthState auth) {
    final me = _selfUser(auth);
    final name = me.displayName.isNotEmpty
        ? me.displayName
        : (me.username.isNotEmpty ? me.username : '用户');
    final uid = auth.userId ?? '';

    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  if (_me != null)
                    UserAvatar(user: _me!, radius: 28)
                  else
                    CircleAvatar(
                      radius: 28,
                      child: Icon(Icons.person, size: 32),
                    ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(name,
                            style: const TextStyle(
                                fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text('UID: $uid',
                            style: const TextStyle(
                                fontSize: 12, color: Colors.grey)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _stat(_me?.discussionCount ?? 0, '主题'),
                  _divider(),
                  _stat(_me?.commentCount ?? 0, '回复'),
                  _divider(),
                  _stat(_me?.points ?? 0, '积分'),
                  _divider(),
                  _stat(_me?.money ?? 0, '金钱'),
                ],
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _openSelf(0),
                  icon: const Icon(Icons.person_outline),
                  label: const Text('查看完整主页'),
                ),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildAccountCard(AuthState auth) {
    final me = _selfUser(auth);
    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.manage_accounts_outlined),
            title: Text('账号', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          _menuTile(Icons.edit_outlined, '编辑资料', () => _openEditProfile(me)),
          _menuTile(
              Icons.lock_outline, '账号与安全', () => _openAccountSecurity(me)),
          ListTile(
            leading: const Icon(Icons.block),
            title: const Text('屏蔽列表'),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const IgnoredUsersPage()),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUpdateCard() {
    final settings = context.watch<SettingsState>();
    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.system_update_alt_outlined),
            title: Text('更新', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          SwitchListTile(
            secondary: const Icon(Icons.autorenew),
            title: const Text('自动检查更新'),
            value: settings.autoCheckUpdate,
            onChanged: (v) {
              settings.setAutoCheckUpdate(v);
              _haptic();
            },
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.update),
            title: const Text('检查更新'),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: _checkUpdate,
          ),
        ],
      ),
    );
  }

  Widget _buildAboutCard() {
    return Card(
      child: Column(
        children: [
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('关于', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(Icons.app_settings_alt_outlined),
            title: const Text('关于本应用'),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const AboutPage())),
          ),
          ListTile(
            leading: const Icon(Icons.verified_outlined),
            title: const Text('开源许可'),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () => showLicensePage(
              context: context,
              applicationName: AppConfig.siteName,
              applicationVersion: AppConfig.appVersion,
            ),
          ),
          ListTile(
            leading: const Icon(Icons.article_outlined),
            title: const Text('运行日志'),
            trailing: const Icon(Icons.chevron_right, size: 20),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const LogsPage())),
          ),
        ],
      ),
    );
  }

  Future<void> _checkUpdate() async {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('正在检查更新…')));

    final result = await UpdateChecker.check();
    if (!mounted) return;

    if (result == null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('检查更新失败，请检查网络后重试')));
      return;
    }

    messenger.hideCurrentSnackBar();
    if (result.hasUpdate) {
      await _showUpdateDialog(result);
    } else {
      messenger.showSnackBar(const SnackBar(content: Text('当前已是最新版本')));
    }
  }

  Future<void> _showUpdateDialog(UpdateResult result) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('发现新版本 ${result.latestVersion}'),
        content: Text(
          '当前版本 ${AppConfig.appVersion}，最新版本 ${result.latestVersion}。',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('稍后'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await _openUrl(result.releaseUrl);
            },
            child: const Text('前往下载'),
          ),
        ],
      ),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e, s) {
      AppLogger.instance.swallow('profile_page', '_openUrl', e, s);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开链接')),
        );
      }
    }
  }

  Widget _menuTile(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      trailing: const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
  }

  Widget _divider() => Container(width: 1, height: 32, color: Colors.black12);

  Widget _stat(int value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text('$value',
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ],
      ),
    );
  }

  List<Widget> _buildGuest() {
    return [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const CircleAvatar(
                radius: 32,
                child: Icon(Icons.person, size: 36),
              ),
              const SizedBox(height: 12),
              const Text('未登录',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: () => Navigator.of(context)
                    .push(
                        MaterialPageRoute(builder: (_) => const WebLoginPage()))
                    .then((_) => _loadMe()),
                icon: const Icon(Icons.login),
                label: const Text('登录'),
              ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _buildAppearanceCard() {
    final settings = context.watch<SettingsState>();
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ListTile(
            leading: Icon(Icons.palette_outlined),
            title: Text('外观', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          if (!settings.dynamicColor) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('应用主题',
                      style: TextStyle(fontSize: 13, color: Colors.grey)),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      for (var i = 0; i < kThemePresets.length; i++)
                        _presetItem(settings, scheme, i),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
          ],
          SwitchListTile(
            secondary: const Icon(Icons.auto_awesome),
            title: const Text('动态取色'),
            value: settings.dynamicColor,
            onChanged: (v) {
              settings.setDynamicColor(v);
              _haptic();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.label_outline),
            title: const Text('显示帖子板块'),
            value: settings.showDiscussionTags,
            onChanged: (v) {
              settings.setShowDiscussionTags(v);
              _haptic();
            },
          ),
          const Divider(height: 1),
          ListTile(
            enabled: settings.showDiscussionTags,
            leading: const Icon(Icons.vertical_align_top),
            title: const Text('板块显示位置'),
            trailing: DropdownButton<CardTagPosition>(
              value: settings.cardTagPosition,
              isDense: true,
              underline: const SizedBox.shrink(),
              onChanged: settings.showDiscussionTags
                  ? (p) {
                      if (p != null) {
                        settings.setCardTagPosition(p);
                        _haptic();
                      }
                    }
                  : null,
              items: [
                for (final p in CardTagPosition.values)
                  DropdownMenuItem(value: p, child: Text(p.label)),
              ],
            ),
          ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.notes),
            title: const Text('显示帖子内容'),
            value: settings.showCardExcerpt,
            onChanged: (v) {
              settings.setShowCardExcerpt(v);
              _haptic();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.event_available_outlined),
            title: const Text('首页签到横幅'),
            value: settings.showCheckinBanner,
            onChanged: (v) {
              settings.setShowCheckinBanner(v);
              _haptic();
            },
          ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.science_outlined),
            title: const Text('开发者模式'),
            subtitle: const Text('签到横幅常驻展开态，便于对版式'),
            value: settings.developerMode,
            onChanged: (v) {
              settings.setDeveloperMode(v);
              _haptic();
            },
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.animation),
            title: const Text('页面过渡动画'),
            trailing: DropdownButton<PageTransitionType>(
              value: settings.pageTransition,
              isDense: true,
              underline: const SizedBox.shrink(),
              onChanged: (t) {
                if (t != null) settings.setPageTransition(t);
              },
              items: [
                for (final t in PageTransitionType.values)
                  DropdownMenuItem(value: t, child: Text(t.label)),
              ],
            ),
          ),
          const Divider(height: 1),
          SwitchListTile(
            secondary: const Icon(Icons.vibration),
            title: const Text('震动反馈'),
            value: settings.hapticsEnabled,
            onChanged: (v) {
              settings.setHaptics(v);
              // 打开时就按当前档位震一下，顺手给了个预览。
              Haptics.play(enabled: v, level: settings.hapticsLevel);
            },
          ),
          // 关闭震动时这一行没有意义，直接收起，列表不留空档。
          if (settings.hapticsEnabled) ...[
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.graphic_eq),
              title: const Text('震动强度'),
              trailing: DropdownButton<HapticsLevel>(
                value: settings.hapticsLevel,
                isDense: true,
                underline: const SizedBox.shrink(),
                onChanged: (l) {
                  if (l == null) return;
                  settings.setHapticsLevel(l);
                  // 选中即试，三档的差别能马上感觉到。
                  Haptics.play(enabled: true, level: l);
                },
                items: [
                  for (final l in HapticsLevel.values)
                    DropdownMenuItem(value: l, child: Text(l.label)),
                ],
              ),
            ),
          ],
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.brightness_6_outlined),
            title: const Text('深色模式'),
            trailing: DropdownButton<ThemeMode>(
              value: settings.themeMode,
              isDense: true,
              underline: const SizedBox.shrink(),
              onChanged: (m) {
                if (m != null) settings.setThemeMode(m);
              },
              items: const [
                DropdownMenuItem(value: ThemeMode.system, child: Text('跟随系统')),
                DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
                DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _presetItem(SettingsState settings, ColorScheme scheme, int index) {
    final preset = kThemePresets[index];
    final selected = settings.themePresetIndex == index;
    return InkWell(
      onTap: () {
        settings.setThemePreset(index);
        _haptic();
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? scheme.primary : Colors.transparent,
            width: 2,
          ),
          color:
              selected ? scheme.primary.withOpacity(0.08) : Colors.transparent,
        ),
        child: Column(
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _dot(preset.primary),
                const SizedBox(width: 4),
                _dot(preset.secondary),
                const SizedBox(width: 4),
                _dot(preset.tertiary),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              preset.name,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                color: selected ? scheme.primary : scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Color color) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.black12, width: 0.5),
      ),
    );
  }

  void _haptic() {
    final settings = context.read<SettingsState>();
    Haptics.play(
      enabled: settings.hapticsEnabled,
      level: settings.hapticsLevel,
    );
  }
}
