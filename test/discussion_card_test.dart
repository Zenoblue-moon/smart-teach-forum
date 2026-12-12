import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/core/utils.dart';
import 'package:smart_teach_client/widgets/discussion_card.dart';

void main() {
  test('首页板块短名只影响展示', () {
    expect(shortBoardName('问题求助专区'), '问题求助');
    expect(shortBoardName('经验交流区'), '经验交流');
    expect(shortBoardName('课表软件'), '课表软件');
  });

  testWidgets('置顶针在左上角，AI 图标在用户名后', (tester) async {
    final doc = ApiDocument({
      'data': [],
      'included': [
        {
          'type': 'users',
          'id': '1',
          'attributes': {'username': 'tester', 'displayName': '测试用户'},
        },
        {
          'type': 'tags',
          'id': '10',
          'attributes': {
            'name': '问题求助专区',
            'slug': 'help',
            'color': '#49e9e6',
            'isChild': false,
          },
        },
        {
          'type': 'tags',
          'id': '11',
          'attributes': {'name': 'AI生成', 'slug': 'ai-generate', 'color': '#8b5cf6', 'isChild': false},
        },
      ],
    });
    doc.indexIncluded();

    final discussion = Discussion.fromJson({
      'type': 'discussions',
      'id': '100',
      'attributes': {
        'title': '一个求助帖',
        'commentCount': 3,
        'participantCount': 2,
        'views': 42,
        'isSticky': false,
        'isTagSticky': true,
        'createdAt': '2026-12-01T10:00:00+08:00',
      },
      'relationships': {
        'user': {'data': {'type': 'users', 'id': '1'}},
        'tags': {
          'data': [
            {'type': 'tags', 'id': '10'},
            {'type': 'tags', 'id': '11'},
          ],
        },
      },
    }, doc);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(width: 400, child: DiscussionCard(discussion: discussion, onTap: () {})),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // 置顶针取代了「板块置顶」文字胶囊
    expect(find.byIcon(Icons.push_pin), findsOneWidget);
    expect(find.text('板块置顶'), findsNothing);
    // 板块名在首页用缩写
    expect(find.text('问题求助'), findsOneWidget);
    expect(find.text('问题求助专区'), findsNothing);
    // AI 机器人图标跟在用户名后
    expect(find.byIcon(Icons.smart_toy_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
