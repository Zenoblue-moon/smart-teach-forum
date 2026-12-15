import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

/// 媒体卡片（网盘、链接、视频、提示块……）统一不描边，只靠底色分层。
const _cloudHtml =
    '<p>下载链接：</p>'
    '<div class="imeepo_cloud cloud_other">'
    '<div class="cloud_describe">'
    '<div class="cloud_title">希沃4K壁纸135张</div>'
    '<div class="cloud_content">'
    '<span class="cloud_type">天翼云盘</span>'
    '<span class="cloud_password cloud_hide3slb"> | 访问码 3slb</span>'
    '</div></div>'
    '<a class="cloud_button" href="https://cloud.189.cn/t/7fYzQbeAvENb">'
    '<i class="fa fa-download"></i></a></div>';

void main() {
  testWidgets('网盘卡只靠底色分层，不再画描边', (tester) async {
    await tester.binding.setSurfaceSize(const Size(380, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF26A03D)),
      home: const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(14),
          child: HtmlContent(html: _cloudHtml),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('希沃4K壁纸135张'), findsOneWidget);

    // 圆角容器都属于卡片；逐个确认 border 为空。
    var cards = 0;
    for (final container in tester.widgetList<Container>(find.byType(Container))) {
      final deco = container.decoration;
      if (deco is BoxDecoration && deco.borderRadius != null) {
        cards++;
        expect(deco.border, isNull, reason: '卡片不应再带描边：$deco');
      }
    }
    expect(cards, greaterThan(0), reason: '至少要检查到网盘卡本身');
    expect(tester.takeException(), isNull);
  });
}
