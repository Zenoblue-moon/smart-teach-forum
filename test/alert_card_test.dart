import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/utils.dart';
import 'package:smart_teach_client/widgets/html_content.dart';

/// 27/9 里的三种实际写法。
const _success =
    '<div id="aaalertbody"><div class="bbalert-box bbsuccess" '
    'style="color:green;background-color:white;border-color:green">'
    '<span>【CSUCCESS 警告框】标题: </span>消息。</div></div>';

const _errorWithP =
    '<div id="aaalertbody"><div class="bbalert-box bberror" '
    'style="color:red;background-color:white;border-color:red">'
    '<span>【DERROR 警告框】标题: </span><p>消息</p></div></div>';

const _custom =
    '<div id="aaalertbody"><div class="aaalert">'
    '<p class="aainner" style="color:red;background-color:black;'
    'border-color:green">【BCUSTOM 警告框】没看出来区别</p></div></div>';

void main() {
  group('警告框解析', () {
    test('标题与消息分开，样式能取到', () {
      final blocks = splitHtmlBlocks(resolveHtmlAssets(_success));
      final alert = blocks.firstWhere((b) => b.isAlert).alert!;

      expect(alert.kind, 'success');
      expect(alert.title, '【CSUCCESS 警告框】标题');
      expect(alert.message, '消息。');
      expect(alert.color, const Color(0xFF008000));
      expect(alert.border, const Color(0xFF008000));
      expect(alert.background, const Color(0xFFFFFFFF));
      // 原 div 不能再留一个空 HTML 块
      expect(blocks.where((b) => b.isHtml), isEmpty);
    });

    test('消息包在 <p> 里也能取出来', () {
      final blocks = splitHtmlBlocks(resolveHtmlAssets(_errorWithP));
      final alert = blocks.firstWhere((b) => b.isAlert).alert!;

      expect(alert.kind, 'error');
      expect(alert.title, '【DERROR 警告框】标题');
      expect(alert.message, '消息');
    });

    test('没有标题的警告框：样式挂在内层 p 上', () {
      final blocks = splitHtmlBlocks(resolveHtmlAssets(_custom));
      final alert = blocks.firstWhere((b) => b.isAlert).alert!;

      expect(alert.title, isEmpty);
      expect(alert.message, contains('没看出来区别'));
      expect(alert.color, const Color(0xFFFF0000));
      expect(alert.background, const Color(0xFF000000));
      expect(alert.border, const Color(0xFF008000));
    });

    test('没有外层 #aaalertbody 也能认', () {
      const html = '<p>前面</p><div class="bbalert-box bbwarning" '
          'style="border-color:darkorange"><span>注意: </span>别这么干</div>';
      final blocks = splitHtmlBlocks(resolveHtmlAssets(html));
      final alert = blocks.firstWhere((b) => b.isAlert).alert!;

      expect(alert.kind, 'warning');
      expect(alert.title, '注意');
      expect(alert.message, '别这么干');
      expect(alert.border, const Color(0xFFFF8C00));
    });

    test('CSS 颜色解析', () {
      expect(parseCssColor('#0a0'), const Color(0xFF00AA00));
      expect(parseCssColor('#0A669B'), const Color(0xFF0A669B));
      expect(parseCssColor('rgb(1, 2, 3)'), const Color(0xFF010203));
      expect(parseCssColor('teal'), const Color(0xFF008080));
      expect(parseCssColor('white'), const Color(0xFFFFFFFF));
      expect(parseCssColor('transparent'), isNull);
      expect(parseCssColor(''), isNull);
    });
  });

  testWidgets('标题与消息各占一行', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: HtmlContent(html: _success),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final title = tester.getRect(find.text('【CSUCCESS 警告框】标题'));
    final message = tester.getRect(find.text('消息。'));

    // 消息在标题下方，不是同一行
    expect(message.top, greaterThanOrEqualTo(title.bottom - 1));
    expect(title.left, message.left);
  });
}
