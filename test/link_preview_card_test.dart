import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/services/link_preview_service.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

void main() {
  testWidgets('外链在正文里渲染成预览卡', (tester) async {
    LinkPreviewService.debugSeed(
      'https://argustask.com/',
      const LinkPreview(
        url: 'https://argustask.com/',
        siteName: 'Argus',
        title: 'Argus · 快速、现代的任务管理器',
        description: '开源的 Windows 任务管理器，原生 GPU 绘制界面。',
        image: '',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HtmlContent(
              html: '<p>项目地址：<a href="https://argustask.com/">官网</a></p>',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Argus · 快速、现代的任务管理器'), findsOneWidget);
    expect(find.text('开源的 Windows 任务管理器，原生 GPU 绘制界面。'), findsOneWidget);
    expect(find.text('Argus'), findsOneWidget);
  });

  testWidgets('站内链接不出预览卡', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HtmlContent(
              html: '<p><a href="https://forum.smart-teach.cn/d/27">编辑指南</a></p>',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(InkWell), findsNothing);
  });

  testWidgets('点正文里的板块胶囊会跳板块', (tester) async {
    String? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HtmlContent(
              html: '<p><a href="https://forum.smart-teach.cn/t/announcement" '
                  'class="TagMention" style="--color:#ea0bbe">'
                  '<span class="TagMention-text">'
                  '<i class="icon fas fa-bullhorn"></i>公告</span></a></p>',
              onTagTap: (slug, name, color) => tapped = slug,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('公告'));
    expect(tapped, 'announcement');
  });
}
