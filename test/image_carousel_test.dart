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

  group('相册高度插值', () {
    test('停在某一页时就用那一页的高度', () {
      expect(carouselPageHeight(0, [200, 400, 300]), 200);
      expect(carouselPageHeight(1, [200, 400, 300]), 400);
      expect(carouselPageHeight(2, [200, 400, 300]), 300);
    });

    test('滑到中途按进度过渡，不会先撑出一块空白', () {
      expect(carouselPageHeight(0.5, [200, 400]), 300);
      expect(carouselPageHeight(1.25, [200, 400, 100]), 325);
    });

    test('越界收敛到首尾', () {
      expect(carouselPageHeight(-1, [200, 400]), 200);
      expect(carouselPageHeight(9, [200, 400]), 400);
    });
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
