import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

void main() {
  late String guide;

  setUpAll(() {
    guide = File('test/fixtures/guide_post.html').readAsStringSync();
  });

  test('网盘卡片整块转成占位节点', () {
    final out = resolveHtmlAssets(guide);
    expect(out.contains('imeepo_cloud'), isFalse);
    expect(out.contains('<cloudbtn'), isFalse);
    expect(out.contains('class="st-cloud"'), isTrue);
    expect(out.contains('data-title="测试蓝奏云"'), isTrue);
    expect(out.contains('data-pwd="密码"'), isTrue);
    expect(out.contains('data-type="lz"'), isTrue);
    expect(out.contains('data-url="https://jizilin2021.lanzoue.com/i7RYX2nahq3c"'), isTrue);
  });

  test('脚本 / iframe 已清理', () {
    final out = resolveHtmlAssets(guide);
    expect(out.contains('<script'), isFalse);
    expect(out.contains('<iframe'), isFalse);
    expect(out.contains('class="st-embed"'), isTrue);
  });

  testWidgets('整篇指南在窄屏渲染无异常', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(child: HtmlContent(html: guide)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // 网盘卡与警示框都实际渲染出来了
    expect(find.text('测试蓝奏云'), findsOneWidget);
    expect(find.textContaining('这是一条严重警告'), findsWidgets);
    expect(find.byIcon(Icons.cloud_download_outlined), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
