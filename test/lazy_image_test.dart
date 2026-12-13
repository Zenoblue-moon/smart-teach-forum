import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

/// 长正文：图片放在很靠后的位置，首屏看不到。
String _longHtml({required bool imageFirst}) {
  final img = '<p><img src="https://x/late.png"></p>';
  final filler = List.generate(
    70,
    (i) => '<p>第 $i 段正文，用来把图片推到屏幕外面去。</p>',
  ).join();
  return imageFirst ? '$img$filler' : '$filler$img';
}

Widget _host(String html, {ScrollController? controller}) {
  return MaterialApp(
    home: Scaffold(
      body: ListView(
        controller: controller,
        children: [HtmlContent(html: html)],
      ),
    ),
  );
}

void main() {
  testWidgets('首屏看不到的图先不创建，滚到附近才加载', (tester) async {
    await tester.pumpWidget(_host(_longHtml(imageFirst: false)));
    await tester.pump(const Duration(milliseconds: 60));

    // 一进帖就只挂首屏：底部的图连控件都不该创建
    expect(find.byType(CachedNetworkImage), findsNothing);

    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byType(CachedNetworkImage), findsWidgets,
        reason: '滚到图片附近后应该开始加载');
  });

  testWidgets('首屏里的图立刻加载，不用等滚动', (tester) async {
    await tester.pumpWidget(_host(_longHtml(imageFirst: true)));
    await tester.pump(const Duration(milliseconds: 60));

    expect(find.byType(CachedNetworkImage), findsWidgets);
  });

  testWidgets('滚到图片附近就提前挂载，不留空白占位', (tester) async {
    await tester.pumpWidget(_host(_longHtml(imageFirst: false)));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(CachedNetworkImage), findsNothing);

    // 一路拖到图片进入「视口 + 1.6 屏」范围：提前一屏挂载，滚到眼前时
    // 内容已经在，用户不会看到一大片占位空白。
    final gesture = await tester.startGesture(const Offset(200, 450));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, -260));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byType(CachedNetworkImage), findsWidgets,
        reason: '滚到图片附近就应提前挂载，不能一直显示空白占位');

    await gesture.up();
    await tester.pump(const Duration(milliseconds: 60));
  });

  testWidgets('直接跳到图片下方，已跳到视口上方的图不再挂载', (tester) async {
    final controller = ScrollController();
    addTearDown(controller.dispose);

    // 图片放在正文中间：首屏看不到，直接跳到底部后它已远在视口上方。
    final before = List.generate(
      100,
      (i) => '<p>图片前面第 $i 段正文，用来把图片推到首屏之外。</p>',
    ).join();
    final after = List.generate(
      200,
      (i) => '<p>图片后面第 $i 段正文，用来把图片推到视口上方。</p>',
    ).join();
    final html = '$before<p><img src="https://x/middle.png"></p>$after';

    await tester.pumpWidget(_host(html, controller: controller));
    await tester.pump(const Duration(milliseconds: 60));
    expect(find.byType(CachedNetworkImage), findsNothing,
        reason: '首屏看不到图片时应保持占位');

    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.byType(CachedNetworkImage), findsNothing,
        reason: '已经跳到视口上方两屏外的图片不应再被挂载');
  });
}
