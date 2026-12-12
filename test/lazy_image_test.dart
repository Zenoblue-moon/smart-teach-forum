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

Widget _host(String html) {
  return MaterialApp(
    home: Scaffold(
      body: ListView(children: [HtmlContent(html: html)]),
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
}
