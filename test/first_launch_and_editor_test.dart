import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_teach_client/app.dart';
import 'package:smart_teach_client/core/config.dart';
import 'package:smart_teach_client/core/services/app_state.dart';
import 'package:smart_teach_client/features/compose/reply_page.dart';
import 'package:smart_teach_client/features/onboarding/welcome_page.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('首次启动显示配置项，保存后重载设置不再引导', (tester) async {
    final settings = SettingsState();
    await settings.load();
    expect(settings.onboardingComplete, isFalse);
    await tester.binding.setSurfaceSize(const Size(360, 740));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: settings, child: const SmartTeachApp()));
    await tester.pumpAndSettle();
    expect(find.byType(WelcomePage), findsOneWidget);
    await tester.tap(find.text('深色'));
    await tester.pumpAndSettle();
    expect(Theme.of(tester.element(find.byType(WelcomePage))).brightness,
        Brightness.dark);
    await tester.tap(find.text('动态取色'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示帖子摘要'));
    await tester.pumpAndSettle();
    // 隔离首页网络请求。
    await tester.pumpWidget(ChangeNotifierProvider.value(
        value: settings, child: const MaterialApp(home: WelcomePage())));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始使用'));
    await tester.pumpAndSettle();
    final next = SettingsState();
    await next.load();
    expect(next.onboardingComplete, isTrue);
    expect(next.themeMode, ThemeMode.dark);
    expect(next.dynamicColor, isFalse);
    expect(next.showCardExcerpt, isFalse);
  });

  Future<ValueNotifier<double>> openReply(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final keyboard = ValueNotifier<double>(0);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: SettingsState(),
      child: MaterialApp(
          builder: (context, child) => ValueListenableBuilder<double>(
                valueListenable: keyboard,
                builder: (context, height, _) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(viewInsets: EdgeInsets.only(bottom: height)),
                    child: child!),
              ),
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                        onPressed: () => showReplySheet<bool>(
                            context,
                            const ReplyPage(
                              discussionId: '42',
                              postId: '8',
                              quoteAuthor: '小林',
                              quoteContent: '原文',
                            )),
                        child: const Text('打开'),
                      )))),
    ));
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    return keyboard;
  }

  final panel = find.byKey(const ValueKey('reply-panel'));
  final handle = find.byKey(const ValueKey('reply-handle'));
  testWidgets('回复半屏上滑展开，收回保留引用与输入，快速关闭也能保存草稿', (tester) async {
    await openReply(tester);
    expect(tester.getSize(panel).height, 380);
    final field = find.byType(TextField);
    final quote = tester.widget<TextField>(field).controller!.text;
    expect(quote, contains('@"小林"#p8'));
    expect(quote, contains('> 原文'));
    await tester.drag(field, const Offset(0, -155));
    await tester.pumpAndSettle();
    expect(tester.getSize(panel).height, 760);
    await tester.drag(handle, const Offset(0, 110));
    await tester.pumpAndSettle();
    expect(tester.getSize(panel).height, 380);
    expect(tester.widget<TextField>(field).controller!.text, quote);
    await tester.enterText(field, '${quote}新回复');
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('${AppConfig.kDraftReplyPrefix}42'), '${quote}新回复');
  });

  testWidgets('点按拖动条展开，键盘弹出后工具栏仍可见', (tester) async {
    final keyboard = await openReply(tester);
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(tester.getSize(panel).height, 760);
    keyboard.value = 320;
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(panel).dy, 440);
    expect(tester.getBottomLeft(find.text('标题')).dy, lessThan(440));
    await tester.tap(find.text('预览'));
    await tester.pumpAndSettle();
    expect(find.text('继续编辑'), findsOneWidget);
  });
}
