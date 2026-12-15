import 'package:flutter_test/flutter_test.dart';

import 'package:smart_teach_client/core/utils.dart';

void main() {
  test('空内容返回空串', () {
    expect(markdownToHtml(''), '');
    expect(markdownToHtml('   \n  '), '');
  });

  test('粗体 / 斜体 / 删除线 / 行内代码', () {
    expect(markdownToHtml('**粗体**'), contains('<strong>'));
    expect(markdownToHtml('*斜体*'), contains('<em>'));
    expect(markdownToHtml('~~删除~~'), contains('<del>'));
    expect(markdownToHtml('`code`'), contains('<code>'));
  });

  test('标题 / 引用 / 链接', () {
    expect(markdownToHtml('# 标题'), contains('<h1'));
    expect(markdownToHtml('> 引用'), contains('<blockquote>'));
    final link = markdownToHtml('[文字](https://example.com)');
    expect(link, contains('<a'));
    expect(link, contains('href="https://example.com"'));
  });

  test('图片', () {
    final html = markdownToHtml('![图](https://forum.smart-teach.cn/a.png)');
    expect(html, contains('<img'));
    expect(html, contains('https://forum.smart-teach.cn/a.png'));
  });

  test('列表', () {
    expect(markdownToHtml('- 一\n- 二'), contains('<ul>'));
    expect(markdownToHtml('1. 一\n2. 二'), contains('<ol>'));
  });

  test('@提及按原文保留，不被吃掉', () {
    final html = markdownToHtml('@"rsy"#p123 你好');
    expect(html, contains('rsy'));
  });

  test('普通换行分段', () {
    expect(markdownToHtml('第一段\n\n第二段'), contains('<p>'));
  });
}
