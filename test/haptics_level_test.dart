import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_teach_client/core/haptics.dart';
import 'package:smart_teach_client/core/services/app_state.dart';
import 'package:smart_teach_client/features/profile/profile_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('三档分别触发不同的系统震动，关闭时一次都不发', () async {
    final types = <String>[];
    final messenger =
        TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        types.add(call.arguments as String);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ));

    for (final level in HapticsLevel.values) {
      await Haptics.play(enabled: true, level: level);
    }
    expect(types, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.heavyImpact',
    ]);

    types.clear();
    for (final level in HapticsLevel.values) {
      await Haptics.play(enabled: false, level: level);
    }
    expect(types, isEmpty);
  });

  test('震动强度默认标准档，并会持久化', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsState();
    await settings.load();
    expect(settings.hapticsLevel, HapticsLevel.medium);

    await settings.setHapticsLevel(HapticsLevel.strong);
    expect(settings.hapticsLevel, HapticsLevel.strong);

    // 新实例从 prefs 恢复，而不是回到默认档。
    final restored = SettingsState();
    await restored.load();
    expect(restored.hapticsLevel, HapticsLevel.strong);

    // 存档值坏掉时回落默认档，不能崩。
    SharedPreferences.setMockInitialValues({'haptics_level': 'wat'});
    final broken = SettingsState();
    await broken.load();
    expect(broken.hapticsLevel, HapticsLevel.medium);
  });

  testWidgets('我的页有震动强度选项，关掉震动后收起', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final settings = SettingsState();
    await settings.load();
    final auth = AuthState();

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthState>.value(value: auth),
        ChangeNotifierProvider<SettingsState>.value(value: settings),
      ],
      child: const MaterialApp(home: ProfilePage()),
    ));
    await tester.pumpAndSettle();

    expect(find.text('震动反馈'), findsOneWidget);
    expect(find.text('震动强度'), findsOneWidget);
    expect(find.text('标准'), findsOneWidget);

    await tester.ensureVisible(find.text('震动反馈'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('震动反馈'));
    await tester.pumpAndSettle();

    expect(settings.hapticsEnabled, isFalse);
    expect(find.text('震动强度'), findsNothing);
    expect(find.text('标准'), findsNothing);
  });
}
