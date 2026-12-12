import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

void main() {
  late String guide1;
  late String guide2;

  setUpAll(() {
    guide1 = File('test/fixtures/guide_post.html').readAsStringSync();
    guide2 = File('test/fixtures/guide_extra_post.html').readAsStringSync();
  });

  group('网盘卡片两种形态', () {
    test('cloudbtn 形态（主帖）', () {
      final out = resolveHtmlAssets(guide1);
      expect(out.contains('<cloudbtn'), isFalse);
      expect(out.contains('imeepo_cloud'), isFalse);
      expect(out.contains('class="st-cloud"'), isTrue);
    });

    test('a.cloud_button 形态（补充帖）', () {
      final out = resolveHtmlAssets(guide2);
      expect(out.contains('imeepo_cloud'), isFalse);
      expect(out.contains('cloud_button'), isFalse);
      expect(out.contains('class="st-cloud"'), isTrue);
      expect(out.contains('data-url="https://example.com/"'), isTrue);
    });
  });

  test('板块标签转成圆形胶囊占位', () {
    final out = resolveHtmlAssets(guide2);
    expect(out.contains('class="TagMention"'), isFalse);
    expect(out.contains('class="st-tagxb"'), isTrue);
    expect(out.contains('data-icon="bullhorn"'), isTrue);
    expect(out.contains('data-color="#ea0bbe"'), isTrue);
    expect(out.contains('data-name="公告"'), isTrue);
    // CSS 变量不该残留
    expect(out.contains('--color'), isFalse);
  });

  testWidgets('播放器不再位于 RichText 内（窗口态可交互）', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HtmlContent(html: guide1)),
        ),
      ),
    );
    await tester.pump();

    final players = find.byWidgetPredicate(
      (w) => w.key is ValueKey && '${w.key}'.contains('embed:'),
    );
    expect(players, findsWidgets);

    var inRichText = 0;
    for (final el in players.evaluate()) {
      el.visitAncestorElements((ancestor) {
        if (ancestor.widget is RichText) inRichText++;
        return true;
      });
    }
    // PlatformView 若被 RichText 包住就收不到触摸，这里必须是 0。
    expect(inRichText, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('补充帖整篇渲染：网盘卡与板块胶囊都在', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HtmlContent(html: guide2)),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('公告'), findsOneWidget);
    expect(find.text('站务版'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_download_outlined), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
