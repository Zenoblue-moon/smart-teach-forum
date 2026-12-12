import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/services/link_preview_service.dart';
import 'package:smart_teach_client/core/utils.dart';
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

  test('卡片顶替链接，前后文字各自成段', () {
    const html = '<p>项目地址：<a href="https://argustask.com/">官网</a>'
        '，开源免费。</p>';

    final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
    final cards = blocks.where((b) => b.isLink).toList();
    expect(cards.length, 1);

    // 链接文字不再重复出现在正文里
    final texts = blocks.where((b) => b.isHtml).map((b) => b.html).toList();
    expect(texts.any((t) => t.contains('官网')), isFalse);
    expect(texts.any((t) => t.contains('项目地址')), isTrue);
    expect(texts.any((t) => t.contains('开源免费')), isTrue);

    // 卡片夹在前后两段文字中间，且前后各是一段
    final i = blocks.indexOf(cards.first);
    expect(blocks[i - 1].isHtml, isTrue);
    expect(blocks[i + 1].isHtml, isTrue);
  });

  test('整段只有一条链接时只留卡片', () {
    const html = '<p><a href="https://argustask.com/">'
        'https://argustask.com/</a></p>';

    final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
    expect(blocks.where((b) => b.isLink).length, 1);
    expect(blocks.where((b) => b.isHtml), isEmpty);
  });

  group('直接抓网页取文字', () {
    test('og 标签齐全时用网页标题与描述', () {
      const html = '<html><head>'
          '<meta property="og:site_name" content="莫宁岛">'
          '<meta property="og:title" content="莫宁岛 · 一个安静的小岛">'
          '<meta property="og:description" content="在这里记录日常，&amp; 一些想法。">'
          '<meta property="og:image" content="/cover.png">'
          '<title>莫宁岛</title></head><body>…</body></html>';

      final p = LinkPreviewService.parseHtml(
        'https://mornheisland.heycrab.xyz/',
        html,
      )!;
      expect(p.siteName, '莫宁岛');
      expect(p.title, '莫宁岛 · 一个安静的小岛');
      expect(p.description, '在这里记录日常，& 一些想法。');
      // 相对地址补成绝对地址
      expect(p.image, 'https://mornheisland.heycrab.xyz/cover.png');
    });

    test('只有 title 时也能拿到文字', () {
      const html = '<head><title>Argus · 快速、现代的任务管理器</title></head>';
      final p = LinkPreviewService.parseHtml('https://argustask.com/', html)!;
      expect(p.title, 'Argus · 快速、现代的任务管理器');
      expect(p.description, isEmpty);
    });

    test('标题只是域名时用描述顶上', () {
      const html = '<head><title>mornheisland.heycrab.xyz</title>'
          '<meta name="description" content="个人主页，记录一些折腾笔记。">'
          '</head>';
      final p = LinkPreviewService.parseHtml(
        'https://mornheisland.heycrab.xyz/',
        html,
      )!;
      expect(p.title, '个人主页，记录一些折腾笔记。');
    });

    test('只有零宽字符的标题不算内容（飞书表单）', () {
      // 飞书问卷页的 <title> 里只有一个 &#8206;（LRM），看着空白却非空。
      const html = '<html><head><title>\u200e</title></head><body></body></html>';
      expect(
        LinkPreviewService.parseHtml(
          'https://my.feishu.cn/share/base/form/shrcnaIvAE70XQ0wbnFEC1K0MJg',
          html,
        ),
        isNull,
      );
    });

    test('什么都没有时返回 null，正文保留原链接文字', () {
      const html = '<head></head><body> </body>';
      expect(
        LinkPreviewService.parseHtml('https://example.com/', html),
        isNull,
      );
    });
  });

  test('只剩域名的结果不算有内容', () {
    const bare = LinkPreview(
      url: 'https://my.feishu.cn/share/base/form/x',
      siteName: '',
      title: 'my.feishu.cn',
      description: '',
      image: '',
    );
    expect(bare.hasContent, isFalse);

    const real = LinkPreview(
      url: 'https://argustask.com/',
      siteName: 'Argus',
      title: 'Argus · 快速、现代的任务管理器',
      description: '',
      image: '',
    );
    expect(real.hasContent, isTrue);
  });

  testWidgets('抓不到预览内容时退回一行链接文字，不画卡片', (tester) async {
    const url = 'https://my.feishu.cn/share/base/form/shrcnaIvAE70XQ0wbnFEC1K0MJg';
    LinkPreviewService.debugSeed(
      url,
      const LinkPreview(
        url: url,
        siteName: '',
        title: 'my.feishu.cn',
        description: '',
        image: '',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HtmlContent(
              html: '<p><a href="$url">问卷直达&gt;&gt;&gt;</a></p>',
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 原文保留，没有卡片（卡片里会有域名）
    expect(find.text('问卷直达>>>'), findsOneWidget);
    expect(find.text('my.feishu.cn'), findsNothing);
  });

  testWidgets('预览抓取期间不闪骨架卡：首帧就是链接文字', (tester) async {
    const url = 'https://my.feishu.cn/share/base/form/shrcnaIvAE70XQ0wbnFEC1K0MJg';
    LinkPreviewService.debugSeed(
      url,
      const LinkPreview(
        url: url,
        siteName: '',
        title: 'my.feishu.cn',
        description: '',
        image: '',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HtmlContent(
              html: '<p><a href="$url">问卷直达&gt;&gt;&gt;</a></p>',
            ),
          ),
        ),
      ),
    );

    // 第一帧结果还没回来，这里必须已经是普通链接文字——以前是一张 78px
    // 高的灰色骨架卡，等一两秒再缩回这行字（3939 那篇就能看到闪一下）。
    expect(find.text('问卷直达>>>'), findsOneWidget);
    final first = tester.getSize(find.byType(HtmlContent)).height;

    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('问卷直达>>>'), findsOneWidget);
    expect(
      tester.getSize(find.byType(HtmlContent)).height,
      first,
      reason: '加载中与加载完成高度一致，不会先冒出一张卡再缩回去',
    );
  });

  testWidgets('站内链接不出预览卡', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HtmlContent(
              html:
                  '<p><a href="https://forum.smart-teach.cn/d/27">编辑指南</a></p>',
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
