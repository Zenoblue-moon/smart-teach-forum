import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design_tokens.dart';
import '../../core/haptics.dart';
import '../../core/services/app_state.dart';
import '../../core/theme_presets.dart';

/// 交互与反馈：震动、页面过渡动画。
class InteractionSettingsPage extends StatelessWidget {
  const InteractionSettingsPage({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();

    return Scaffold(
      appBar: AppBar(title: const Text('交互与反馈')),
      body: ListView(
        padding: const EdgeInsets.all(AppTokens.spaceLg),
        children: [
          Card(
            child: Column(
              children: [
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
              ],
            ),
          ),
          const SizedBox(height: AppTokens.spaceSm),
          Card(
            child: ListTile(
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
          ),
        ],
      ),
    );
  }
}
