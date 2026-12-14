import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design_tokens.dart';
import '../../core/card_prefs.dart';
import '../../core/services/app_state.dart';
import '../../core/theme_presets.dart';
import '../../core/haptics.dart';

/// 外观设置：深色模式、主题预设、动态取色。
class AppearanceSettingsPage extends StatelessWidget {
  const AppearanceSettingsPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('外观')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        children: [
          Card(
            child: Column(
              children: [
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
                      DropdownMenuItem(
                          value: ThemeMode.system, child: Text('跟随系统')),
                      DropdownMenuItem(value: ThemeMode.light, child: Text('浅色')),
                      DropdownMenuItem(value: ThemeMode.dark, child: Text('深色')),
                    ],
                  ),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.auto_awesome),
                  title: const Text('动态取色'),
                  subtitle: const Text('跟随壁纸生成配色，开启后不使用预设主题'),
                  value: settings.dynamicColor,
                  onChanged: (v) {
                    settings.setDynamicColor(v);
                    Haptics.play(
                        enabled: settings.hapticsEnabled,
                        level: settings.hapticsLevel);
                  },
                ),
              ],
            ),
          ),
          if (!settings.dynamicColor) ...[
            const SizedBox(height: AppTokens.spaceSm),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(AppTokens.spaceLg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('配色预设',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: AppTokens.spaceMd),
                    Wrap(
                      spacing: 14,
                      runSpacing: 14,
                      children: [
                        for (var i = 0; i < kThemePresets.length; i++)
                          _PresetSwatch(settings: settings, scheme: scheme, index: i),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: AppTokens.spaceSm),
          Card(
            child: ListTile(
              leading: const Icon(Icons.list_alt),
              title: const Text('列表与卡片'),
              subtitle: const Text('板块标签、内容摘要'),
              trailing: const Icon(Icons.chevron_right, size: 20),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                    builder: (_) => const CardSettingsPage()),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 列表与卡片：板块标签的显示位置、是否显示内容摘要。
class CardSettingsPage extends StatelessWidget {
  const CardSettingsPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();
    void haptic() => Haptics.play(
        enabled: settings.hapticsEnabled, level: settings.hapticsLevel);

    return Scaffold(
      appBar: AppBar(title: const Text('列表与卡片')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        children: [
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.text_fields),
                  title: const Text('工具栏显示功能名'),
                  value: settings.toolbarLabels,
                  onChanged: (v) {
                    settings.setToolbarLabels(v);
                    haptic();
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  secondary: const Icon(Icons.label_outline),
                  title: const Text('显示帖子板块'),
                  value: settings.showDiscussionTags,
                  onChanged: (v) {
                    settings.setShowDiscussionTags(v);
                    haptic();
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
                              haptic();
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
                  subtitle: const Text('在卡片里显示正文摘要'),
                  value: settings.showCardExcerpt,
                  onChanged: (v) {
                    settings.setShowCardExcerpt(v);
                    haptic();
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 主题预设色块。
class _PresetSwatch extends StatelessWidget {
  const _PresetSwatch({
    Key? key,
    required this.settings,
    required this.scheme,
    required this.index,
  }) : super(key: key);

  final SettingsState settings;
  final ColorScheme scheme;
  final int index;

  @override
  Widget build(BuildContext context) {
    final preset = kThemePresets[index];
    final selected = settings.themePresetIndex == index;
    return GestureDetector(
      onTap: () {
        settings.setThemePreset(index);
        Haptics.play(
            enabled: settings.hapticsEnabled, level: settings.hapticsLevel);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: preset.primary,
              shape: BoxShape.circle,
              border: Border.all(
                color: selected ? scheme.primary : Colors.transparent,
                width: 2.5,
              ),
            ),
            child: selected
                ? const Icon(Icons.check, color: Colors.white, size: 20)
                : null,
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 56,
            child: Text(
              preset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
