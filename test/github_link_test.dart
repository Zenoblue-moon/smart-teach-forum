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

    test('没有 github-embed 标记的普通仓库链接也出卡', () {
      // 帖子 3900：正文里是普通 <a>，论坛没输出 github-embed 标记，
      // 而服务端抓 github.com 经常 5 秒超时，之前整段没有卡。
      const post = '<p>Windows 10/11，MIT 开源。<br>\n'
          '项目地址：<a href="https://github.com/love-code-yeyixiao/'
          'ListeningIsNotLinger" rel="ugc noopener nofollow" target="_blank">'
          'https://github.com/love-code-yeyixiao/ListeningIsNotLinger</a></p>'
          '<p>发行版下载地址：<a href="https://github.com/love-code-yeyixiao/'
          'ListeningIsNotLinger/releases/tag/v0.1.1">Release Alpha v0.1.1</a></p>';

      final blocks = splitHtmlBlocks(resolveHtmlAssets(post));
      final repos = blocks.where((b) => b.isGithub).toList();
      // 仓库主页和 release 页属于同一个仓库，只出一张卡。
      expect(repos.length, 1);
      expect(repos.first.github!.repo, 'ListeningIsNotLinger');
      expect(blocks.any((b) => b.isLink), isFalse);
      // 段落文字不能被吞掉
      expect(blocks.any((b) => b.isHtml && b.html.contains('MIT 开源')), isTrue);
    });

    test('issue / 讨论 / 用户链接不出仓库卡（帖子 107）', () {
      // 发布日志里「#181」「#321」这类引用一条接一条，都指向同一个仓库；
      // 以前每条都画一张仓库卡，整篇被同一张卡刷屏。
      const post = '<ul>'
          '<li><p>多行组件 (<a href="https://github.com/ClassIsland/'
          'ClassIsland/issues/181">#181</a>)</p></li>'
          '<li><p>调课面板 <a href="https://github.com/ClassIsland/'
          'ClassIsland/issues/321">#321</a> <a href="https://github.com/'
          'ClassIsland/ClassIsland/issues/373">#373</a></p></li>'
          '<li><p>协议说明 <a href="https://github.com/ClassIsland/'
          'ClassIsland/discussions/697">#697</a> by <a href="https://github.com/'
          'itsHenry35">@itsHenry35</a></p></li>'
          '</ul>';

      final blocks = splitHtmlBlocks(resolveHtmlAssets(post));
      expect(blocks.where((b) => b.isGithub), isEmpty);
      // 也不该退化成普通预览卡，更不该占掉别的链接的配额。
      expect(blocks.where((b) => b.isLink), isEmpty);
      // 正文和 #编号 都还在
      expect(blocks.any((b) => b.isHtml && b.html.contains('#181')), isTrue);
    });

    test('同一仓库在一篇帖子里只出一张卡', () {
      const post = '<p><a href="https://github.com/a/b">仓库</a></p>'
          '<p><a href="https://github.com/a/b/releases">发布页</a></p>'
          '<p><a href="https://github.com/A/B/tree/main">源码</a></p>';

      final blocks = splitHtmlBlocks(resolveHtmlAssets(post));
      expect(blocks.where((b) => b.isGithub).length, 1);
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
    test('标题里的外链也切成预览卡（帖子 3832）', () {
      const html = '<h2>立即体验&gt;&gt;&gt; '
          '<a href="https://mornheisland.heycrab.xyz/?utm_source=stcn" '
          'rel="ugc noopener nofollow" target="_blank">'
          'https://mornheisland.heycrab.xyz/?utm_source=stcn</a></h2>';

      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      final links = blocks.where((b) => b.isLink).toList();
      expect(links.length, 1);
      expect(links.first.link!.url,
          'https://mornheisland.heycrab.xyz/?utm_source=stcn');
      // 标题本身不能被吞掉
      expect(blocks.any((b) => b.isHtml && b.html.contains('立即体验')), isTrue);
    });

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
