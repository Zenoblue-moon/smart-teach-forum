import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';

void main() {
  group('图片段落切块', () {
    test('纯图片段落切成独立图片块', () {
      const html = '<p>截图</p>'
          '<p><a rel="" target="" data-fancybox="single" '
          'href="https://forum.smart-teach.cn/assets/files/a.png">'
          '<img src="https://forum.smart-teach.cn/assets/files/a.png" '
          'alt="" loading="lazy"></a></p>';

      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      final images = blocks.where((b) => b.isImage).toList();

      expect(images.length, 1);
      expect(images.first.image!.url,
          'https://forum.smart-teach.cn/assets/files/a.png');
      // 图片前后的文字段落仍然保留
      expect(blocks.where((b) => b.isHtml).length, 1);
      // 图片所在的空 <p> 不能留下一个空 HTML 块（那正是「图片下方空白」的来源）
      for (final b in blocks.where((b) => b.isHtml)) {
        expect(b.html.contains('<img'), isFalse);
      }
    });

    test('懒加载图片回退到 data-lazy-src', () {
      const html = '<p><img src="" data-lazy-src="/assets/files/b.jpg"></p>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      final image = blocks.firstWhere((b) => b.isImage).image!;
      expect(image.url, contains('/assets/files/b.jpg'));
    });

    test('一段多图各占一个块', () {
      const html = '<p><img src="https://x/1.png"><img src="https://x/2.png"></p>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      expect(blocks.where((b) => b.isImage).length, 2);
    });

    test('图文混排段落不切块（保留原段落）', () {
      const html = '<p>看图<img src="https://x/c.png">说明</p>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      expect(blocks.where((b) => b.isImage), isEmpty);
      expect(blocks.any((b) => b.isHtml && b.html.contains('<img')), isTrue);
    });
  });
}
