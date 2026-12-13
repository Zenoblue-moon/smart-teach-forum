import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/services/forum_service.dart';

const _root = {
  'data': {
    'type': 'forums',
    'id': '1',
    'attributes': {
      'totalOnlineUsers': 8,
      'afrux-forum-stats-widget.stats': {
        'discussionCount': {
          'label': '主题',
          'icon': 'far fa-comments',
          'value': 3745,
          'prettyValue': '3.75K',
        },
        'userCount': {
          'label': '用户',
          'icon': 'fas fa-users',
          'value': 1865,
          'prettyValue': '1.87K',
        },
        'commentPostCount': {
          'label': '回复',
          'icon': 'far fa-comment-dots',
          'value': 44116,
          'prettyValue': '44.12K',
        },
      },
      'fof-forum-statistics-widget.discussionsCount': 3616,
      'fof-forum-statistics-widget.postsCount': 44116,
      'fof-forum-statistics-widget.usersCount': 1865,
      'fof-forum-statistics-widget.lastUserId': '8',
      'afrux-top-posters-widget.topPosterCounts': {'268': '485', '1494': '377'},
      'justoverclock-staff-members-widget.selectedGroups': '1,7,6,4,5',
    },
    'relationships': {
      'onlineUsers': {
        'data': [
          {'type': 'users', 'id': '8'},
          {'type': 'users', 'id': '59'},
        ]
      },
      'topPosters': {
        'data': [
          {'type': 'users', 'id': '268'},
          {'type': 'users', 'id': '1494'},
        ]
      },
      'groups': {
        'data': [
          {'type': 'groups', 'id': '1'},
          {'type': 'groups', 'id': '4'},
        ]
      },
    },
  },
  'included': [
    {
      'type': 'users',
      'id': '8',
      'attributes': {'username': 'AlanCRL', 'displayName': 'AlanCRL'},
    },
    {
      'type': 'users',
      'id': '59',
      'attributes': {'username': 'u59', 'displayName': 'u59'},
    },
    {
      'type': 'users',
      'id': '268',
      'attributes': {'username': 'CreeperAWA', 'displayName': 'CreeperAWA'},
    },
    {
      'type': 'users',
      'id': '1494',
      'attributes': {'username': 'ZCYZL', 'displayName': 'ZCYZL'},
    },
    {
      'type': 'groups',
      'id': '1',
      'attributes': {
        'nameSingular': '管理员',
        'color': '#B72A2A',
        'icon': 'fas fa-wrench',
      },
    },
    {
      'type': 'groups',
      'id': '4',
      'attributes': {
        'nameSingular': '版主',
        'color': '#80349E',
        'icon': 'fas fa-bolt',
      },
    },
  ],
};

http.Response _json(Object data, [int status = 200]) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(data)),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  tearDown(() {
    ApiClient.instance.httpClient = http.Client();
    ApiClient.instance.setSession(null, null);
    ApiClient.instance.setToken(null);
  });

  test('getForumOverview 解析在线用户/两处统计/月活榜单/管理组', () async {
    final mock = MockClient((request) async {
      if (request.url.path.endsWith('/users')) {
        return _json({'data': <Object>[]});
      }
      return _json(_root);
    });

    ApiClient.instance.httpClient = mock;

    final o = await ForumService.instance.getForumOverview();
    expect(o, isNotNull);

    expect(o!.totalOnlineUsers, 8);
    expect(o.onlineUsers.length, 2);
    expect(o.onlineUsers.first.username, 'AlanCRL');

    // 统计 A：主题 / 用户 / 回复。
    expect(o.stats.length, 3);
    expect(o.stats[0].label, '主题');
    expect(o.stats[0].value, 3745);

    // 统计 B。
    expect(o.discussions, 3616);
    expect(o.posts, 44116);
    expect(o.users, 1865);
    expect(o.lastUser?.username, 'AlanCRL');

    // 月活榜单。
    expect(o.topPosters.length, 2);
    expect(o.topPosters.first.user.username, 'CreeperAWA');
    expect(o.topPosters.first.count, 485);

    // 管理组定义（selectedGroups 里的 1、4 在 groups 关系里）。
    expect(o.staffGroups.length, 2);
    expect(o.staffGroups.map((g) => g.name), contains('管理员'));
    expect(o.staffGroups.map((g) => g.name), contains('版主'));
  });

  test('getStaffMembers 按组过滤并解析身份组', () async {
    final mock = MockClient((request) async {
      return _json({
        'data': [
          {
            'type': 'users',
            'id': '1',
            'attributes': {'username': 'boss', 'displayName': 'Boss'},
            'relationships': {
              'groups': {
                'data': [
                  {'type': 'groups', 'id': '1'}
                ]
              }
            },
          }
        ],
        'included': [
          {
            'type': 'groups',
            'id': '1',
            'attributes': {
              'nameSingular': '管理员',
              'color': '#B72A2A',
              'icon': 'fas fa-wrench',
            },
          }
        ],
      });
    });

    ApiClient.instance.httpClient = mock;

    final members =
        await ForumService.instance.getStaffMembers('1,7,6,4,5');
    expect(members.length, 1);
    expect(members.first.user.username, 'boss');
    expect(members.first.group.name, '管理员');
  });
}
