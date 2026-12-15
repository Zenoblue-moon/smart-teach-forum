import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/widgets/discussion_card.dart';

void main() {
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
    // 板块名用官方全名，不再缩成「问题求助」
    expect(find.text('问题求助专区'), findsOneWidget);
    expect(find.text('问题求助'), findsNothing);
    // AI 机器人图标跟在用户名后
    expect(find.byIcon(Icons.smart_toy_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('窄屏 360 下板块标签也一定看得见，且不丢时间/数据', (tester) async {
    // Flutter 3.0 还是 TestWindow 这套 API
    tester.binding.window.physicalSizeTestValue = const Size(360, 800);
    tester.binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(tester.binding.window.clearPhysicalSizeTestValue);
    addTearDown(tester.binding.window.clearDevicePixelRatioTestValue);

    final doc = ApiDocument({
      'data': [],
      'included': [
        {
          'type': 'users',
          'id': '1',
          'attributes': {'username': 'tester', 'displayName': '一个名字比较长的测试用户'},
        },
        {
          'type': 'tags',
          'id': '10',
          'attributes': {
            'name': '综合辅助工具',
            'slug': 'tool',
            'color': '#49e9e6',
            'isChild': false,
          },
        },
      ],
    });
    doc.indexIncluded();

    final discussion = Discussion.fromJson({
      'type': 'discussions',
      'id': '100',
      'attributes': {
        'title': '一个标题',
        'commentCount': 1280,
        'views': 20480,
        'createdAt': '2026-12-01T10:00:00+08:00',
      },
      'relationships': {
        'user': {'data': {'type': 'users', 'id': '1'}},
        'tags': {
          'data': [
            {'type': 'tags', 'id': '10'},
          ],
        },
      },
    }, doc);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              DiscussionCard(discussion: discussion, onTap: () {}),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // 板块名必须在卡片范围内，不能被挤出去
    final chip = find.text('综合辅助工具');
    expect(chip, findsOneWidget);
    final rect = tester.getRect(chip);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(360));

    // 时间、评论、浏览一个都不能少
    expect(find.byIcon(Icons.chat_bubble_outlined), findsOneWidget);
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.text('1.3k'), findsOneWidget);
    expect(find.text('20.5k'), findsOneWidget);
    // 布局不能溢出
    expect(tester.takeException(), isNull);
  });
}
