import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

const _html = '<p>看这个视频：</p>'
    '<span data-s9e-mediaembed="bilibili" style="display:inline-block;width:100%;max-width:640px">'
    '<span style="display:block;position:relative;padding-bottom:56.25%">'
    '<iframe allowfullscreen loading="lazy" scrolling="no" '
    'src="//player.bilibili.com/player.html?aid=&amp;bvid=1SSfDYmEa4&amp;page=&amp;autoPlay=0" '
    'style="border:0;height:100%;left:0;position:absolute;width:100%"></iframe>'
    '</span></span>';

void main() {
  test('预处理把 iframe 换成播放器占位节点', () {
    final out = resolveHtmlAssets(_html);
    expect(out.contains('<iframe'), isFalse);
    expect(out.contains('class="st-embed"'), isTrue);
    expect(out.contains('data-platform="bilibili"'), isTrue);
    // 播放地址补全协议（属性里保留 HTML 实体转义）
    expect(out.contains('data-src="https://player.bilibili.com/player.html?aid='), isTrue);
    expect(out.contains('bvid=1SSfDYmEa4'), isTrue);
    // 落地页换成用户可读的视频页
    expect(out.contains('data-landing="https://www.bilibili.com/video/1SSfDYmEa4"'), isTrue);
  });

  testWidgets('正文渲染出帖内播放器封面', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HtmlContent(html: _html),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('点击在帖内播放'), findsOneWidget);
    expect(find.text('哔哩哔哩'), findsOneWidget);
    // BV 号作为副标题，确认地址解析正确
    expect(find.text('1SSfDYmEa4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
