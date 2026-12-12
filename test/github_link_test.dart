import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/services/link_preview_service.dart';
import 'package:smart_teach_client/core/utils.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

void main() {
  group('GitHub 仓库链接', () {
    const html = '<p>同时源代码已按照AGPL-v3协议开放分发：'
        '<a class="Github-embed github-repo-link" '
        'href="https://github.com/HeyCrab3/MornheIsland" target="" rel="">'
        '<i class="fab fa-github" aria-hidden="true"></i>'
        'HeyCrab3/MornheIsland</a></p>';

    test('切成仓库块，段落文字保留、原链接不残留', () {
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      final gh = blocks.firstWhere((b) => b.isGithub).github!;

      expect(gh.owner, 'HeyCrab3');
      expect(gh.repo, 'MornheIsland');
      expect(gh.fullName, 'HeyCrab3/MornheIsland');
      expect(blocks.any((b) => b.isHtml && b.html.contains('AGPL-v3')), isTrue);
      expect(blocks.any((b) => b.html.contains('github-embed')), isFalse);
      // 端到端解析不应再把 GitHub 当外链出普通预览卡
      expect(blocks.where((b) => b.isLink), isEmpty);
    });

    test('仓库地址可带 .git 与尾斜杠', () {
      const link = '<p><a class="github-embed" '
          'href="https://github.com/Zenoblue-moon/smart-teach-forum.git">'
          'Zenoblue-moon/smart-teach-forum</a></p>';
      final gh = splitHtmlBlocks(resolveHtmlAssets(link))
          .firstWhere((b) => b.isGithub)
          .github!;
      expect(gh.owner, 'Zenoblue-moon');
      expect(gh.repo, 'smart-teach-forum');
    });

    testWidgets('渲染成仓库卡而不是一行斜体名字', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: HtmlContent(html: html)),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('HeyCrab3/MornheIsland'), findsOneWidget);
      expect(find.text('GitHub 仓库'), findsOneWidget);
    });
  });

  group('普通外链预览', () {
    test('标题只是域名、又没有描述和图时不出卡', () {
      expect(
        LinkPreviewService.isBareTitle(
          'mornheisland.heycrab.xyz',
          'https://mornheisland.heycrab.xyz/',
          '',
        ),
        isTrue,
      );
      expect(
        LinkPreviewService.isBareTitle(
          'https://mornheisland.heycrab.xyz/',
          'https://mornheisland.heycrab.xyz/',
          '',
        ),
        isTrue,
      );
      expect(
        LinkPreviewService.isBareTitle(
          'Argus · 快速、现代的任务管理器',
          'https://argustask.com/',
          'Argus',
        ),
        isFalse,
      );
    });
  });
}
