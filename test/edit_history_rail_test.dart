import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/features/discussion/edit_history_page.dart';

PostRevision _rev(int n) => PostRevision.fromJson(
      {
        'id': '$n',
        'attributes': {
          'revision': n,
          'createdAt': '2026-12-01T10:00:00+08:00',
        },
      },
      ApiDocument(const <String, dynamic>{'data': null}),
    );

Color? _color(WidgetTester tester, int tile, String key) {
  final container = tester.widget<Container>(
    find.descendant(
      of: find.byType(RevisionTimelineTile).at(tile),
      matching: find.byKey(ValueKey(key)),
    ),
  );
  return container.color;
}

/// 时间轴此前把首尾判断写反：顶部（最新）隐藏的是下段、底部（最早）
/// 隐藏的是上段，于是每条记录只有上面一截短杠、下面断开，末尾还多出
/// 一截悬空的线。这里钉住：第一条无上段、最后一条无下段、中间连续。
void main() {
  testWidgets('编辑记录时间轴首尾收口，中间连续', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              for (var i = 0; i < 3; i++)
                RevisionTimelineTile(
                  revision: _rev(3 - i),
                  isCurrent: i == 0,
                  hideTop: i == 0,
                  hideBottom: i == 2,
                  onTap: () {},
                ),
            ],
          ),
        ),
      ),
    );

    // 首条：没有上段，下段接着往下走
    expect(_color(tester, 0, 'rail-top'), Colors.transparent);
    expect(_color(tester, 0, 'rail-bottom'), isNot(Colors.transparent));

    // 中间：上下都画
    expect(_color(tester, 1, 'rail-top'), isNot(Colors.transparent));
    expect(_color(tester, 1, 'rail-bottom'), isNot(Colors.transparent));

    // 末条：下段收口
    expect(_color(tester, 2, 'rail-top'), isNot(Colors.transparent));
    expect(_color(tester, 2, 'rail-bottom'), Colors.transparent);

    // 相邻两条的竖线要接上：上一条下段的底边 == 下一条上段的顶边
    final bottom0 = tester.getRect(find.descendant(
      of: find.byType(RevisionTimelineTile).at(0),
      matching: find.byKey(const ValueKey('rail-bottom')),
    ));
    final top1 = tester.getRect(find.descendant(
      of: find.byType(RevisionTimelineTile).at(1),
      matching: find.byKey(const ValueKey('rail-top')),
    ));
    expect((bottom0.bottom - top1.top).abs(), lessThan(0.6));
    expect((bottom0.center.dx - top1.center.dx).abs(), lessThan(0.6));
  });
}
