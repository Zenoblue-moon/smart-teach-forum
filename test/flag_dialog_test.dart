import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/features/discussion/discussion_page.dart';

/// 举报弹窗：选中的那一项原先走 ListTile 的 selectedColor（主色），
/// 看上去和「提交举报」按钮一个颜色，像链接。现在正文一律用正文色，
/// 选中只靠圆点和字重。
void main() {
  testWidgets('举报选项文字用正文色，不与提交按钮同色', (tester) async {
    final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF3B82F6));

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: scheme),
        home: const Scaffold(body: FlagDialog(postNumber: 3)),
      ),
    );
    await tester.pumpAndSettle();

    // 默认选中「垃圾信息」，它此前会变成主色
    final selected = tester.widget<Text>(find.text('垃圾信息'));
    expect(selected.style?.color, scheme.onSurface);

    final other = tester.widget<Text>(find.text('不当内容'));
    expect(other.style?.color, scheme.onSurface);

    final hint = tester.widget<Text>(find.text('广告、刷屏、无意义的重复内容'));
    expect(hint.style?.color, scheme.onSurfaceVariant);

    // 「取消」是次要操作，不该抢主色
    final cancel =
        tester.widget<TextButton>(find.widgetWithText(TextButton, '取消'));
    expect(
      cancel.style?.foregroundColor?.resolve(<MaterialState>{}),
      scheme.onSurfaceVariant,
    );
  });
}
