import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';

void main() {
  group('链接预览切分', () {
    test('独立段落的外链补一张预览卡', () {
      const html = '<p>项目地址：<a href="https://argustask.com/" '
          'rel="ugc noopener nofollow">https://argustask.com/</a></p>';
      final blocks = splitHtmlBlocks(html);
      final links = blocks.where((b) => b.isLink).toList();
      expect(links.length, 1);
      expect(links.first.link!.url, 'https://argustask.com/');
      // 段落本身仍要渲染，不能整段被吞掉
      expect(blocks.where((b) => b.isHtml).length, 1);
    });

    test('列表项外链不切块，保留完整列表给渲染层画卡片', () {
      const html = '<ul>'
          '<li><p>项目地址：<a href="https://github.com/svenstaro/genact">'
          'svenstaro/genact</a></p></li>'
          '<li><p>开发者：Sven-Hendrik Haase</p></li>'
          '</ul>';
      final blocks = splitHtmlBlocks(html);
      expect(blocks.length, 1);
      expect(blocks.single.isHtml, isTrue);
      expect(blocks.single.html, html);
    });

    test('站内跳转 / 图片 / 网盘按钮不出卡', () {
      const html = '<p><a href="https://forum.smart-teach.cn/d/27">帖子</a></p>'
          '<p><a href="https://example.com/a.png">截图</a></p>'
          '<p><a class="cloud_button" href="https://pan.baidu.com/s/1">网盘</a></p>';
      expect(splitHtmlBlocks(html).where((b) => b.isLink), isEmpty);
    });

    test('同一链接只补一次，整篇最多四张', () {
      final buffer = StringBuffer()
        ..write('<p><a href="https://a.com/">A</a></p>')
        ..write('<p><a href="https://a.com/">A again</a></p>');
      for (var i = 0; i < 8; i++) {
        buffer.write('<p><a href="https://site$i.com/">站点 $i</a></p>');
      }
      final links =
          splitHtmlBlocks(buffer.toString()).where((b) => b.isLink).toList();
      expect(links.length, 4);
      expect(links.map((b) => b.link!.url).toSet().length, 4);
    });

    test('没有外链时仍是单个 HTML 块（不额外拆段）', () {
      const html = '<p>纯文字段落</p><p>第二段</p>';
      final blocks = splitHtmlBlocks(html);
      expect(blocks.length, 1);
      expect(blocks.first.isHtml, isTrue);
    });
  });

  group('网易云播放条高度', () {
    test('单曲 height=66 抬到 96，避免进度条被裁', () {
      const html = '<p><span data-s9e-mediaembed="music163">'
          '<span><iframe src="//music.163.com/outchain/player?type=2&amp;id=1'
          '&amp;auto=0&amp;height=66"></iframe></span></span></p>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      final embed = blocks.firstWhere((b) => b.isEmbed).embed!;
      expect(embed.platform, 'netease');
      expect(embed.fixedHeight, 96);
    });

    test('歌单自带高度保持原样', () {
      const html = '<p><span data-s9e-mediaembed="music163">'
          '<span><iframe src="//music.163.com/outchain/player?type=0&amp;id=2'
          '&amp;auto=0&amp;height=330"></iframe></span></span></p>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      expect(blocks.firstWhere((b) => b.isEmbed).embed!.fixedHeight, 330);
    });
  });

  test('网易云落地页指向歌曲详情页（outchain 页在手机浏览器播不了）', () {
    const html = '<p><span data-s9e-mediaembed="music163">'
        '<span><iframe src="//music.163.com/outchain/player?type=2&amp;id=2134556742'
        '&amp;auto=0&amp;height=66"></iframe></span></span></p>';
    final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
    final embed = blocks.firstWhere((b) => b.isEmbed).embed!;
    expect(embed.landing, 'https://music.163.com/#/song?id=2134556742');
  });

  test('移动版 /m/outchain 换成桌面播放页，双层转义也还原', () {
    const html = '<p><span data-s9e-mediaembed="music163"><span>'
        '<iframe src="//music.163.com/m/outchain/player?type=2&amp;amp;id=2134556742'
        '&amp;amp;auto=0&amp;amp;height=66"></iframe></span></span></p>';
    final embed =
        splitHtmlBlocks(resolveHtmlAssets(html)).firstWhere((b) => b.isEmbed).embed!;
    expect(embed.src,
        'https://music.163.com/outchain/player?type=2&id=2134556742&auto=0&height=66');
    expect(embed.landing, 'https://music.163.com/#/song?id=2134556742');
  });
}
