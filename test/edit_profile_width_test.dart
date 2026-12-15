import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/features/profile/edit_profile_page.dart';

/// 编辑资料页此前沿用全局 cardTheme 的横向 margin（16），再叠加列表自身的
/// 16 留白，卡片左右一共缩进 32，比「我的」页窄 32px，两页边线对不齐。
/// 这里钉住：卡片左右距屏幕都是 16，与「我的」页一致。
void main() {
  testWidgets('编辑资料页卡片与「我的」页同宽（左右各 16 留白）', (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final user = ForumUser.fromJson({
      'id': '1',
      'attributes': {'username': 'tester', 'displayName': '测试用户'},
    });

    await tester.pumpWidget(MaterialApp(home: EditProfilePage(user: user)));
    await tester.pump();

    final cards = find.byType(Card);
    expect(cards, findsWidgets);

    final screenWidth = tester.getSize(find.byType(EditProfilePage)).width;
    final first = tester.getRect(cards.first);
    expect(first.left, closeTo(16, 0.5));
    expect(first.right, closeTo(screenWidth - 16, 0.5));
  });
}
