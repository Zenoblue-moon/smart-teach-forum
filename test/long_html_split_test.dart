import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';

String _paras(int count, {int chars = 300}) {
  final buffer = StringBuffer();
  for (var i = 0; i < count; i++) {
    buffer.write('<p>${'第$i段内容' * (chars ~/ 6)}</p>');
  }
  return buffer.toString();
}

void main() {
  group('splitLongHtml 超长正文切分', () {
    test('短正文不切', () {
      final html = '<p>只有一小段</p>';
      expect(splitLongHtml(html), [html]);
    });

    test('长正文在顶层段落边界切开，拼回去与原文一致', () {
      final html = _paras(20);
      final chunks = splitLongHtml(html);

      expect(chunks.length, greaterThan(1));
      expect(chunks.join(), html);
      for (final chunk in chunks) {
        expect(chunk.startsWith('<p>'), isTrue);
        expect(chunk.endsWith('</p>'), isTrue);
      }
    });

    test('不在 blockquote 内部下刀', () {
      final quote = '<blockquote><p>${'引用内容' * 200}</p>'
          '<p>${'第二段引用' * 200}</p></blockquote>';
      final html = _paras(4) + quote + _paras(4);
      final chunks = splitLongHtml(html);

      expect(chunks.length, greaterThan(1));
      expect(chunks.join(), html);
      // 引用块必须整块落在同一个 chunk 里。
      final holder = chunks.where((c) => c.contains('<blockquote>')).toList();
      expect(holder.length, 1);
      expect(holder.first.contains('</blockquote>'), isTrue);
    });

    test('列表 / 代码块同样整块保留', () {
      final list = '<ul>${List.generate(80, (i) => '<li>条目 $i</li>').join()}</ul>';
      final code = '<pre><code>${'some_code_line();\n' * 200}</code></pre>';
      final html = _paras(6) + list + _paras(6) + code + _paras(6);
      final chunks = splitLongHtml(html);

      expect(chunks.join(), html);
      expect(chunks.where((c) => c.contains('<ul>')).length, 1);
      expect(chunks.where((c) => c.contains('<pre>')).length, 1);
    });

    test('标签不配平时整段返回，不冒险切', () {
      final broken = '<div><p>${'没闭合的正文' * 400}';
      expect(splitLongHtml(broken), [broken]);
    });

    test('长度刚好够阈值但只有一个块时也不切', () {
      final html = '<p>${'很长的一段话' * 600}</p>';
      expect(splitLongHtml(html).length, 1);
    });
  });
}
