import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/config.dart';
import '../../core/services/app_state.dart';
import '../../widgets/app_mark.dart';
import '../profile/ai_settings_page.dart';

/// 设置项与「我的 → 设置」共用状态，完成后由根组件切换到首页。
class WelcomePage extends StatefulWidget {
  const WelcomePage({Key? key}) : super(key: key);

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage> {
  bool _saving = false;

  Future<void> _finish() async {
    setState(() => _saving = true);
    try {
      await context.read<SettingsState>().completeOnboarding();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('无法保存设置，请重试')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Column(children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 12),
                  children: [
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.auto_awesome_rounded,
                          color: scheme.tertiary, size: 24),
                      const SizedBox(width: 18),
                      const AppMark(),
                      const SizedBox(width: 18),
                      Icon(Icons.star_rounded,
                          color: scheme.secondary, size: 24),
                    ]),
                    const SizedBox(height: 18),
                    Text('欢迎使用 ${AppConfig.appName}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text('先选好外观和阅读偏好，随时可在「我的 → 设置」修改。',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.5, color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 24),
                    _ModePicker(settings: settings),
                    const SizedBox(height: 16),
                    Material(
                      color: theme.cardTheme.color ?? scheme.surface,
                      borderRadius: BorderRadius.circular(24),
                      clipBehavior: Clip.antiAlias,
                      child: Column(children: [
                        SwitchListTile(
                          secondary: Icon(Icons.palette_rounded,
                              color: scheme.primary),
                          title: const Text('动态取色'),
                          subtitle: const Text('Android 12 及以上可跟随壁纸配色'),
                          value: settings.dynamicColor,
                          onChanged: settings.setDynamicColor,
                        ),
                        const Divider(indent: 64, height: 1),
                        SwitchListTile(
                          secondary:
                              Icon(Icons.notes_rounded, color: scheme.primary),
                          title: const Text('显示帖子摘要'),
                          subtitle: const Text('在列表里预览正文'),
                          value: settings.showCardExcerpt,
                          onChanged: settings.setShowCardExcerpt,
                        ),
                        const Divider(indent: 64, height: 1),
                        SwitchListTile(
                          secondary: Icon(Icons.text_fields_rounded,
                              color: scheme.primary),
                          title: const Text('工具栏文字'),
                          subtitle: const Text('发帖和回复时显示工具名称'),
                          value: settings.toolbarLabels,
                          onChanged: settings.setToolbarLabels,
                        ),
                        const Divider(indent: 64, height: 1),
                        ListTile(
                          leading: Icon(Icons.auto_awesome_rounded,
                              color: scheme.primary),
                          title: const Text('AI 总结'),
                          subtitle: Text(
                              settings.aiConfigured ? '已配置' : '可选，需自行配置模型和密钥'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const AiSettingsPage()),
                          ),
                        ),
                      ]),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: ElevatedButton(
                  onPressed: _saving ? null : _finish,
                  style: ElevatedButton.styleFrom(
                    elevation: 0,
                    minimumSize: const Size(double.infinity, 54),
                    primary: scheme.primary,
                    onPrimary: scheme.onPrimary,
                    shape: const StadiumBorder(),
                  ),
                  child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Text('开始使用',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 20),
                      ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ModePicker extends StatelessWidget {
  const _ModePicker({Key? key, required this.settings}) : super(key: key);
  final SettingsState settings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget option(ThemeMode mode, String title, IconData icon) {
      final active = settings.themeMode == mode;
      final color =
          active ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;
      return Expanded(
          child: Semantics(
        selected: active,
        button: true,
        child: Material(
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          color: active ? scheme.secondaryContainer : Colors.transparent,
          child: InkWell(
            onTap: () => settings.setThemeMode(mode),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(children: [
                Icon(active ? Icons.check_rounded : icon, color: color),
                const SizedBox(height: 4),
                Text(title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight:
                            active ? FontWeight.bold : FontWeight.normal)),
              ]),
            ),
          ),
        ),
      ));
    }

    return Container(
      decoration: BoxDecoration(
        color: scheme.surfaceVariant.withOpacity(.45),
        borderRadius: BorderRadius.circular(22),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(children: [
        option(ThemeMode.system, '跟随系统', Icons.brightness_auto_rounded),
        option(ThemeMode.light, '浅色', Icons.light_mode_rounded),
        option(ThemeMode.dark, '深色', Icons.dark_mode_rounded),
      ]),
    );
  }
}
