import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';

/// [details] 折叠块：整块切出、标题本地化。黑幕 `>!内容!<` 的块级形态
/// `<details class="spoiler">` 在网页端也是默认收起的折叠块，一并切出。
void main() {
  group('details 折叠块切块', () {
    test('默认 Details 标题切块并本地化成「详情」', () {
      const html = '<details><summary>Details</summary><p>正文</p></details>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));

      final d = blocks.firstWhere((b) => b.isDetails).details!;
      expect(d.title, '详情');
      expect(d.html, '<p>正文</p>');
    });

    test('自定义标题原样保留', () {
      const html = '<details><summary>点我看配置</summary><p>正文</p></details>';
      final d =
          splitHtmlBlocks(resolveHtmlAssets(html)).firstWhere((b) => b.isDetails).details!;
      expect(d.title, '点我看配置');
      expect(d.html, contains('正文'));
    });

    test('黑幕 <details class="spoiler"> 也折叠，无 summary 标题为「详情」', () {
      const html = '<details class="spoiler"><p>黑幕内容</p></details>';
      final d =
          splitHtmlBlocks(resolveHtmlAssets(html)).firstWhere((b) => b.isDetails).details!;
      expect(d.title, '详情');
      expect(d.html, '<p>黑幕内容</p>');
    });

    test('黑幕 <details class="spoiler"> 带 summary 时用 summary 作标题', () {
      const html =
          '<details class="spoiler"><summary>剧透</summary><p>黑幕内容</p></details>';
      final d =
          splitHtmlBlocks(resolveHtmlAssets(html)).firstWhere((b) => b.isDetails).details!;
      expect(d.title, '剧透');
      expect(d.html, '<p>黑幕内容</p>');
    });
  });
}
