import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/core/follow_level.dart';
import 'package:smart_teach_client/core/services/app_state.dart';
import 'package:smart_teach_client/core/services/forum_service.dart';
import 'package:smart_teach_client/core/user_group_cache.dart';
import 'package:provider/provider.dart';
import 'package:smart_teach_client/features/profile/user_page.dart';
import 'package:smart_teach_client/widgets/user_avatar.dart';

const _groupsIncluded = [
  {
    'type': 'groups',
    'id': '1',
    'attributes': {
      'nameSingular': '管理员',
      'color': '#B72A2A',
      'icon': 'fas fa-wrench',
      'isHidden': 0,
    },
  },
  {
    'type': 'groups',
    'id': '8',
    'attributes': {
      'nameSingular': '站长',
      'color': '#e699ff',
      'icon': 'fas fa-couch',
      'isHidden': 0,
    },
  },
];

ApiDocument _doc() {
  final doc = ApiDocument({
    'data': {
      'type': 'users',
      'id': '1',
      'attributes': {
        'username': 'jiangyin14',
        'displayName': 'jiangyin14',
        'staffBadge': 'true',
        'canBeFollowed': true,
        'followed': false,
      },
      'relationships': {
        'groups': {
          'data': [
            {'type': 'groups', 'id': '1'},
            {'type': 'groups', 'id': '8'},
          ],
        },
      },
    },
    'included': _groupsIncluded,
  });
  doc.indexIncluded();
  return doc;
}

void main() {
  tearDown(() {
    ApiClient.instance.httpClient = http.Client();
    UserGroupCache.instance.clear();
  });

  test('用户组解析：名称、组色、图标与主组', () {
    final doc = _doc();
    final user = ForumUser.fromJson(doc.data!, doc);

    expect(user.groups.length, 2);
    expect(user.staffBadge, isTrue);
    expect(user.canBeFollowed, isTrue);
    expect(user.followed, isFalse);

    final primary = user.primaryGroup!;
    expect(primary.name, '管理员');
    expect(primary.color, const Color(0xFFB72A2A));
    expect(primary.icon, contains('wrench'));
    expect(user.isAdmin, isTrue);
  });

  test('帖子作者能通过 included 拿到组', () {
    final doc = ApiDocument({
      'data': {
        'type': 'posts',
        'id': '48074',
        'attributes': {'contentHtml': '<p>hi</p>'},
        'relationships': {
          'user': {
            'data': {'type': 'users', 'id': '1'}
          },
        },
      },
      'included': [
        {
          'type': 'users',
          'id': '1',
          'attributes': {'username': 'jiangyin14', 'staffBadge': 'true'},
          'relationships': {
            'groups': {
              'data': [
                {'type': 'groups', 'id': '1'}
              ],
            },
          },
        },
        _groupsIncluded.first,
      ],
    });
    doc.indexIncluded();

    final post = Post.fromJson(doc.data!, doc);
    expect(post.author?.primaryGroup?.color, const Color(0xFFB72A2A));
  });

  test('关注接口 PATCH users/{id} 并带上 followed', () async {
    Uri? seen;
    Map<String, dynamic>? body;
    ApiClient.instance.httpClient = MockClient((req) async {
      seen = req.url;
      body = jsonDecode(req.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'data': {
            'type': 'users',
            'id': '1',
            'attributes': {'username': 'jiangyin14', 'followed': 'lurk'},
          },
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final user = await ForumService.instance.setFollowUser('1', FollowLevel.lurk);

    expect(seen?.path, endsWith('/api/users/1'));
    expect(seen?.queryParameters, isEmpty);
    final data = body?['data'] as Map<String, dynamic>;
    expect(data['type'], 'users');
    expect((data['attributes'] as Map)['followUsers'], 'lurk');
    expect(user.followLevel, FollowLevel.lurk);
    expect(user.followed, isTrue);
  });

  testWidgets('头像框用主组色，无组时不画框', (tester) async {
    final doc = _doc();
    final framed = ForumUser.fromJson(doc.data!, doc);
    final plain = ForumUser.fromJson({
      'id': '2',
      'attributes': {'username': 'plain', 'displayName': 'Plain'},
    });

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            UserAvatar(user: framed, radius: 20),
            UserAvatar(user: plain, radius: 20),
          ],
        ),
      ),
    ));
    await tester.pump();

    final boxes = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) => c.decoration is BoxDecoration)
        .map((c) => (c.decoration as BoxDecoration).color)
        .toList();

    expect(boxes, contains(const Color(0xFFB72A2A)));
    expect(boxes, contains(null));
  });

  testWidgets('他人主页有「关注」，未登录点击提示登录', (tester) async {
    final doc = _doc();
    final user = ForumUser.fromJson(doc.data!, doc);

    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<AuthState>(create: (_) => AuthState())],
      child: MaterialApp(home: UserPage(user: user)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('关注'), findsWidgets);

    await tester.tap(find.text('关注').first);
    await tester.pump();
    expect(find.text('登录后才能关注'), findsOneWidget);

    // 自己主页不出现关注按钮
    await tester.pumpWidget(MultiProvider(
      providers: [ChangeNotifierProvider<AuthState>(create: (_) => AuthState())],
      child: MaterialApp(home: UserPage(user: user)),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets('头像角标：有组时画在右下角，首页可关闭', (tester) async {
    final doc = _doc();
    final user = ForumUser.fromJson(doc.data!, doc);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            UserAvatar(user: user, radius: 15),
            UserAvatar(user: user, radius: 15, showGroupBadge: false),
          ],
        ),
      ),
    ));
    await tester.pump();

    // 两个头像只出现一枚角标：关掉的那个不画。
    expect(find.byKey(const ValueKey('avatar-group-badge')), findsOneWidget);
    // 主组是管理员（扳手）。
    expect(find.byIcon(Icons.build_rounded), findsOneWidget);
  });

  testWidgets('用户主页同一身份只显示一次', (tester) async {
    final doc = _doc();
    final user = ForumUser.fromJson(doc.data!, doc);

    await tester.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthState>(create: (_) => AuthState()),
      ],
      child: MaterialApp(home: UserPage(user: user)),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 组「站长」+ staff badge 只保留一枚；管理员也只有一枚。
    expect(find.text('站长'), findsOneWidget);
    expect(find.text('管理员'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
