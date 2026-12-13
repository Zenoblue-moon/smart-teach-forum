import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

Widget _host(String html) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(child: HtmlContent(html: html)),
    ),
  );
}

void main() {
  _sameUrlsGroup();

  const threeImages = '<p><img src="https://x/1.png"></p>'
      '<p><img src="https://x/2.png"></p>'
      '<p><img src="https://x/3.png"></p>';

  testWidgets('多图在图片上直接左右滑就能翻页', (tester) async {
    await tester.pumpWidget(_host(threeImages));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('1 / 3'), findsOneWidget);

    // 不用点开大图，直接在图片区域左滑
    await tester.fling(find.byType(PageView), const Offset(-400, 0), 1200);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('2 / 3'), findsOneWidget);
    expect(find.text('1 / 3'), findsNothing);
  });

  testWidgets('多图带左右按钮，点一下翻一张，到头置灰', (tester) async {
    await tester.pumpWidget(_host(threeImages));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byIcon(Icons.chevron_left), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('2 / 3'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3 / 3'), findsOneWidget);

    // 最后一张再点右箭头不再前进
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3 / 3'), findsOneWidget);
  });

  group('翻页不改变容器高度', () {
    testWidgets('横图与竖图混排，翻到哪一页高度都一样', (tester) async {
      // 模拟真实比例：第一张横图、第二张竖屏截图。
      debugSeedImageRatio('https://x/1.png', 1.9);
      debugSeedImageRatio('https://x/2.png', 0.56);
      debugSeedImageRatio('https://x/3.png', 1.0);
      addTearDown(debugResetImageRatios);

      await tester.pumpWidget(_host(threeImages));
      await tester.pump(const Duration(milliseconds: 50));

      final before = tester.getSize(find.byType(PageView)).height;
      expect(before, greaterThan(0));

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      expect(find.text('2 / 3'), findsOneWidget);
      expect(
        tester.getSize(find.byType(PageView)).height,
        before,
        reason: '翻到竖图时容器不能长高，否则下面的楼层会被整体推走',
      );

      await tester.tap(find.byIcon(Icons.chevron_right));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(PageView)).height, before);
    });

    testWidgets('占位高度就按封面比例算，挂载后不会二次变化', (tester) async {
      debugSeedImageRatio('https://x/1.png', 0.56);
      addTearDown(debugResetImageRatios);

      await tester.pumpWidget(_host(threeImages));
      // 首帧结束后的 postFrameCallback 才挂载，等一帧再取尺寸。
      await tester.pump(const Duration(milliseconds: 50));
      final h1 = tester.getSize(find.byType(PageView)).height;
      await tester.pump(const Duration(milliseconds: 300));
      final h2 = tester.getSize(find.byType(PageView)).height;
      expect(h2, h1);
      expect(h1, greaterThan(300), reason: '竖图应明显高于 4:3 的 262');
    });
  });

  testWidgets('图库经历零宽布局再恢复时不触发 PageView 空指针', (tester) async {
    var width = 390.0;
    late StateSetter resize;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) {
          resize = setState;
          return Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: const SingleChildScrollView(
                child: HtmlContent(html: threeImages),
              ),
            ),
          );
        }),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(PageView), findsOneWidget);

    resize(() => width = 0);
    await tester.pump();
    resize(() => width = 390);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(tester.takeException(), isNull);
    expect(find.text('1 / 3'), findsOneWidget);
  });

  testWidgets('单图不出左右按钮', (tester) async {
    await tester.pumpWidget(
      _host('<p><img src="https://x/only.png"></p>'),
    );
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(PageView), findsNothing);
    expect(find.byIcon(Icons.chevron_right), findsNothing);
  });
}

void _sameUrlsGroup() {
  group('同一批图不重复重置比例', () {
    PostImage img(String u) => PostImage(url: u);

    test('内容相同、List 对象不同 → 视为同一批', () {
      // 父级 rebuild 会重新 split 出新的 List，引用必然不同。
      expect(
        sameImageUrls([img('a'), img('b')], [img('a'), img('b')]),
        isTrue,
      );
    });

    test('地址或顺序变了才算换了图', () {
      expect(sameImageUrls([img('a')], [img('b')]), isFalse);
      expect(sameImageUrls([img('a'), img('b')], [img('b'), img('a')]), isFalse);
      expect(sameImageUrls([img('a')], [img('a'), img('b')]), isFalse);
    });
  });
}
