import 'package:dynamic_color/test_utils.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_teach_client/app.dart';
import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/config.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/core/services/app_state.dart';
import 'package:smart_teach_client/features/onboarding/welcome_page.dart';
import 'package:smart_teach_client/features/profile/user_page.dart';

void main() {
  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('个人主页 ${mode.name} 模式下的底色、折叠顶栏和封面按钮', (tester) async {
      final window = tester.binding.window;
      window.physicalSizeTestValue = const Size(390, 844);
      window.devicePixelRatioTestValue = 1;
      addTearDown(window.clearPhysicalSizeTestValue);
      addTearDown(window.clearDevicePixelRatioTestValue);
      DynamicColorTestingUtils.setMockDynamicColors(sampleOfCorePalette);
      SharedPreferences.setMockInitialValues({
        AppConfig.kTestDataMode: true,
        AppConfig.kThemeMode: mode.name,
      });
      final settings = SettingsState();
      await settings.load();
      addTearDown(() => ApiClient.instance.setTestDataMode(false));
      await tester.pumpWidget(MultiProvider(providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider(create: (_) => AuthState()),
      ], child: const SmartTeachApp()));
      await tester.pumpAndSettle();

      final light = mode == ThemeMode.light;
      final page = Color(light ? 0xFFF6F8F6 : 0xFF141614);
      void checkTheme(ThemeData theme) {
        expect(theme.scaffoldBackgroundColor, page);
        expect(theme.cardTheme.color,
            light ? Colors.white : const Color(0xFF1E211E));
        expect(theme.appBarTheme.backgroundColor,
            light ? Colors.white : const Color(0xFF1A1D1A));
        expect(theme.navigationBarTheme.backgroundColor,
            light ? Colors.white : const Color(0xFF262A26));
      }

      final start = tester.element(find.byType(WelcomePage));
      final dynamicPrimary = Theme.of(start).colorScheme.primary;
      checkTheme(Theme.of(start));
      Navigator.of(start).push(MaterialPageRoute<void>(
        builder: (_) => UserPage(
            user: ForumUser.fromJson({
          'attributes': {
            'username': 'teacherchen',
            'displayName': '陈老师',
            'canBeIgnored': true
          },
        })),
      ));
      await tester.pumpAndSettle();

      void checkHeader({bool overCover = true}) {
        final theme = Theme.of(tester.element(find.byType(UserPage)));
        checkTheme(theme);
        final appBar = tester.widget<SliverAppBar>(find.byType(SliverAppBar));
        expect(appBar.backgroundColor, page);
        expect(appBar.scrolledUnderElevation, 0);
        for (final label in ['返回', 'Feed 订阅链接', '屏蔽此用户']) {
          final button = find.byTooltip(label);
          expect(button, findsOneWidget);
          final hitArea = tester.getSize(button);
          expect(hitArea.width, greaterThanOrEqualTo(kMinInteractiveDimension));
          expect(
              hitArea.height, greaterThanOrEqualTo(kMinInteractiveDimension));
          final icon = tester.widget<Icon>(
              find.descendant(of: button, matching: find.byType(Icon)));
          expect(find.descendant(of: button, matching: find.byType(Ink)),
              findsNothing);
          expect(
              find.descendant(of: button, matching: find.byType(DecoratedBox)),
              findsNothing);
          expect(icon.color,
              overCover ? Colors.white : theme.colorScheme.onSurface);
          expect(icon.shadows, overCover ? isNotEmpty : isNull);
          if (!overCover) {
            final a = icon.color!.computeLuminance();
            final b = page.computeLuminance();
            final ratio = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
            expect(ratio, greaterThanOrEqualTo(4.5), reason: label);
          }
        }
      }

      checkHeader();
      expect(
          find.descendant(
            of: find.byType(FlexibleSpaceBar),
            matching: find
                .byWidgetPredicate((w) => w is ColoredBox && w.color == page),
          ),
          findsWidgets);
      await settings.setDynamicColor(false);
      await tester.pumpAndSettle();
      expect(
          Theme.of(tester.element(find.byType(UserPage))).colorScheme.primary,
          isNot(dynamicPrimary));
      checkHeader();

      final scroll =
          tester.state<NestedScrollViewState>(find.byType(NestedScrollView));
      final outer = scroll.outerController;
      expect(outer.position.maxScrollExtent, greaterThan(0));
      final maxScroll = outer.position.maxScrollExtent;
      // 内层列表还在顶部时，封面也能完全收起。检查换色前后和反向展开。
      for (final remaining in [
        maxScroll / 2,
        kToolbarHeight / 2 + 1,
        kToolbarHeight / 2 - 1,
        0.0,
        maxScroll,
        0.0
      ]) {
        outer.jumpTo(maxScroll - remaining);
        await tester.pumpAndSettle();
        expect(outer.offset, closeTo(maxScroll - remaining, .1));
        checkHeader(overCover: remaining > kToolbarHeight / 2);
      }
      await settings.setDynamicColor(true);
      await tester.pumpAndSettle();
      checkHeader(overCover: false);
      await tester.tap(find.byTooltip('Feed 订阅链接'));
      await tester.pumpAndSettle();
      expect(find.text('RSS'), findsOneWidget);
      expect(find.text('Atom'), findsOneWidget);
      await tester.tapAt(const Offset(16, 160));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('返回'));
      await tester.pumpAndSettle();
      expect(find.byType(UserPage), findsNothing);
      expect(find.byType(WelcomePage), findsOneWidget);
    });
  }
}
