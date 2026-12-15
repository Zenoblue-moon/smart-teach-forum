import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/services/webview_theme.dart';
import 'package:smart_teach_client/core/services/webview_tuning.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('smart_teach/webview');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance!.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('深色底色通过原生通道传给 WebView', () async {
    MethodCall? last;
    TestDefaultBinaryMessengerBinding.instance!.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      last = call;
      return true;
    });

    await WebViewTuning.allowMixedContent(
      backgroundColor: WebViewTheme.darkBackground,
    );

    expect(last?.method, 'allowMixedContent');
    expect(last?.arguments['backgroundColor'], WebViewTheme.darkBackground.value);
  });

  test('不传底色时参数表为空（保持旧调用兼容）', () async {
    MethodCall? last;
    TestDefaultBinaryMessengerBinding.instance!.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      last = call;
      return true;
    });

    await WebViewTuning.allowMixedContent();

    expect(last?.arguments, isEmpty);
  });

  testWidgets('深色判定跟随 ThemeData', (tester) async {
    late bool dark;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Builder(builder: (context) {
          dark = WebViewTheme.isDark(context);
          return const SizedBox.shrink();
        }),
      ),
    );
    expect(dark, isTrue);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light(),
        home: Builder(builder: (context) {
          dark = WebViewTheme.isDark(context);
          return const SizedBox.shrink();
        }),
      ),
    );
    // MaterialApp 用 AnimatedTheme 切换，等 200ms 动画走完再判断。
    await tester.pump(const Duration(milliseconds: 300));
    expect(dark, isFalse);
  });
}
