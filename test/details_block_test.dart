import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';

/// [details] 折叠块：整块切出、标题本地化；黑幕 `<details class="spoiler">`
/// 是另一种语义，不能被误伤成折叠块。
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

    test('黑幕 <details class="spoiler"> 不折叠', () {
      const html = '<details class="spoiler"><p>黑幕内容</p></details>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      expect(blocks.where((b) => b.isDetails), isEmpty);
      // 黑幕保持为普通 HTML，交给渲染层的黑幕逻辑。
      expect(blocks.where((b) => b.isHtml).isNotEmpty, isTrue);
    });
  });
}
