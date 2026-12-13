import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';

/// 服务端给 `[details]` 补的默认标题是写死的英文 "Details"，
/// 展示层要换成中文；用户自己写的标题不动。
void main() {
  test('默认 Details 标题本地化成「详情」', () {
    expect(
      localizeHtmlLabels('<details><summary>Details</summary><p>正文</p></details>'),
      '<details><summary>详情</summary><p>正文</p></details>',
    );
  });

  test('大小写和多余空白都认', () {
    expect(
      localizeHtmlLabels('<summary class="x">  DETAILS </summary>'),
      '<summary class="x">详情</summary>',
    );
  });

  test('自定义标题原样保留', () {
    const html = '<details><summary>点我看配置</summary><p>正文</p></details>';
    expect(localizeHtmlLabels(html), html);
  });

  test('没有 summary 的 HTML 直接返回', () {
    const html = '<p>普通正文</p>';
    expect(localizeHtmlLabels(html), html);
    expect(localizeHtmlLabels(''), '');
  });
}
