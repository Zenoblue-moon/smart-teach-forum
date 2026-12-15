import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/core/services/forum_service.dart';

http.Response _json(Object body) => http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Map<String, dynamic> _postJson() => {
      'type': 'posts',
      'id': '48078',
      'attributes': {
        'number': 3,
        'contentHtml': '<p>改过的内容</p>',
        'content': '改过的内容',
        'canEdit': true,
        'canFlag': true,
        'canDelete': false,
        'contentType': 'comment',
        'isApproved': true,
        'createdAt': '2026-12-13T00:00:00+00:00',
      },
      'relationships': {
        'user': {
          'data': {'type': 'users', 'id': '7'}
        }
      },
    };

void main() {
  tearDown(() {
    ApiClient.instance.httpClient = http.Client();
  });

  group('模型新字段', () {
    test('讨论的关注方式：null / follow / ignore / not_follow', () {
      ApiDocument docWith(Object? v) => ApiDocument({
            'data': {
              'type': 'discussions',
              'id': '1',
              'attributes': {'title': 't', 'subscription': v},
            },
            'included': <dynamic>[],
          });

      var d = docWith('follow');
      expect(Discussion.fromJson(d.data!, d).subscription, 'follow');

      d = docWith('ignore');
      expect(Discussion.fromJson(d.data!, d).subscription, 'ignore');

      d = docWith('not_follow');
      expect(Discussion.fromJson(d.data!, d).subscription, isNull);

      d = docWith(null);
      expect(Discussion.fromJson(d.data!, d).subscription, isNull);
    });

    test('帖子原文与举报权限来自 attributes', () {
      final doc = ApiDocument({
        'data': _postJson(),
        'included': <dynamic>[],
      });
      final p = Post.fromJson(doc.data!, doc);
      expect(p.rawContent, '改过的内容');
      expect(p.canFlag, isTrue);
      expect(p.canEdit, isTrue);
    });
  });

  test('updatePost 用 PATCH /posts/{id} 提交原文', () async {
    http.Request? seen;
    ApiClient.instance.httpClient = MockClient((request) async {
      seen = request;
      return _json({
        'data': _postJson(),
        'included': [
          {
            'type': 'users',
            'id': '7',
            'attributes': {'username': 'hurui', 'displayName': 'hurui'},
          }
        ],
      });
    });

    final updated =
        (await ForumService.instance.updatePost('48078', '改过的内容'))!;

    expect(seen?.method, 'PATCH');
    expect(seen?.url.path, '/api/posts/48078');
    expect(seen?.url.queryParameters['include'], 'user');
    final data = (jsonDecode(seen!.body) as Map)['data'] as Map;
    expect(data['type'], 'posts');
    expect((data['attributes'] as Map)['content'], '改过的内容');
    expect(updated.rawContent, '改过的内容');
  });

  test('updatePost 遇到 204 返回 null，不再误判为失败', () async {
    // 回归：部分扩展/审核流程 PATCH 成功但无响应体，旧代码 `doc.data!`
    // 会抛空指针，界面显示「保存失败」，其实内容已经改好了。
    ApiClient.instance.httpClient = MockClient((request) async {
      expect(request.method, 'PATCH');
      return http.Response('', 204);
    });

    final updated = await ForumService.instance.updatePost('48078', '新内容');
    expect(updated, isNull);
  });

  test('updatePost 遇到 2xx 非 JSON 响应体也按成功处理', () async {
    // 回归：反向代理 / 扩展可能在 200 里塞一段 HTML，旧代码会抛
    // 「无法解析的内容」，界面提示保存失败。
    ApiClient.instance.httpClient = MockClient((request) async {
      expect(request.method, 'PATCH');
      return http.Response('<html>ok</html>', 200,
          headers: {'content-type': 'text/html'});
    });

    final updated = await ForumService.instance.updatePost('48078', '新内容');
    expect(updated, isNull);
  });

  test('updatePost 失败后回查：内容已落库则按成功返回', () async {
    // 回归：PATCH 超时 / 5xx，但服务端其实已经保存。旧代码直接抛错，
    // 用户看到「保存失败」，重新进帖子却发现内容已经改好。
    var patchCalled = false;
    ApiClient.instance.httpClient = MockClient((request) async {
      if (request.method == 'PATCH') {
        patchCalled = true;
        return http.Response('{"errors":[{"detail":"boom"}]}', 500);
      }
      expect(request.method, 'GET');
      return _json({
        'data': {
          ..._postJson(),
          'attributes': {
            ...(_postJson()['attributes'] as Map),
            'content': '新内容',
          },
        },
        'included': <dynamic>[],
      });
    });

    final updated = await ForumService.instance.updatePost('48078', '新内容');
    expect(patchCalled, isTrue);
    expect(updated, isNotNull);
    expect(updated!.content.trim(), '新内容');
  });

  test('updatePost 失败且线上内容未变时仍然报错', () async {
    ApiClient.instance.httpClient = MockClient((request) async {
      if (request.method == 'PATCH') {
        return http.Response('{"errors":[{"detail":"forbidden"}]}', 403);
      }
      return _json({
        'data': _postJson(),
        'included': <dynamic>[],
      });
    });

    await expectLater(
      ForumService.instance.updatePost('48078', '没保存上的内容'),
      throwsA(isA<ApiException>()),
    );
  });

  test('copyWithContent 用本地内容兜底并标记已编辑', () {
    final doc = ApiDocument({
      'data': _postJson(),
      'included': <dynamic>[],
    });
    doc.indexIncluded();
    final post = Post.fromJson(doc.data!, doc);

    final updated = post.copyWithContent('第一行\n第二行\n\n新段落');
    expect(updated.id, post.id);
    expect(updated.rawContent, '第一行\n第二行\n\n新段落');
    expect(updated.contentHtml, contains('<p>第一行<br>第二行</p>'));
    expect(updated.contentHtml, contains('<p>新段落</p>'));
    expect(updated.editedAt, isNotNull);
  });

  test('setDiscussionSubscription 用 PATCH /discussions/{id} 提交 subscription', () async {
    http.Request? seen;
    ApiClient.instance.httpClient = MockClient((request) async {
      seen = request;
      return _json({
        'data': {
          'type': 'discussions',
          'id': '1',
          'attributes': {'title': 't', 'subscription': 'ignore'},
        },
        'included': <dynamic>[],
      });
    });

    final d = await ForumService.instance
        .setDiscussionSubscription('1', 'ignore');

    expect(seen?.method, 'PATCH');
    expect(seen?.url.path, '/api/discussions/1');
    final data = (jsonDecode(seen!.body) as Map)['data'] as Map;
    expect((data['attributes'] as Map)['subscription'], 'ignore');
    expect(d.subscription, 'ignore');
  });

  test('flagPost 用 POST /flags 带 post 关系', () async {
    http.Request? seen;
    ApiClient.instance.httpClient = MockClient((request) async {
      seen = request;
      return _json({'data': {'type': 'flags', 'id': '9'}});
    });

    await ForumService.instance
        .flagPost('48078', reason: 'off_topic', reasonDetail: '偏题了');

    expect(seen?.method, 'POST');
    expect(seen?.url.path, '/api/flags');
    final data = (jsonDecode(seen!.body) as Map)['data'] as Map;
    expect(data['type'], 'flags');
    expect((data['attributes'] as Map)['reason'], 'off_topic');
    expect((data['attributes'] as Map)['reasonDetail'], '偏题了');
    final rel = (data['relationships'] as Map)['post'] as Map;
    expect((rel['data'] as Map)['id'], '48078');
  });
}
