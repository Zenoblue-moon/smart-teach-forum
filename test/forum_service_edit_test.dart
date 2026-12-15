import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/services/forum_service.dart';

void main() {
  tearDown(() {
    ApiClient.instance.httpClient = http.Client();
  });

  test('getEditHistory 用 id 查询 diff，并解析版本与编辑者', () async {
    Uri? seen;
    ApiClient.instance.httpClient = MockClient((req) async {
      seen = req.url;
      return http.Response(
        jsonEncode({
          'data': [
            {
              'type': 'diff',
              'id': '9001',
              'attributes': {
                'revision': 2,
                'createdAt': '2026-12-01T10:00:00+00:00',
                'previewHtml': '<p>第二版内容</p>',
              },
              'relationships': {
                'actor': {
                  'data': {'type': 'users', 'id': '5'}
                },
              },
            }
          ],
          'included': [
            {
              'type': 'users',
              'id': '5',
              'attributes': {'username': 'editor', 'displayName': '编辑者'},
            }
          ],
        }),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });

    final list = await ForumService.instance.getEditHistory('47725');

    expect(seen?.path, endsWith('/api/diff'));
    expect(seen?.queryParameters['id'], '47725');
    expect(list.length, 1);
    expect(list.first.revision, 2);
    expect(list.first.previewHtml, contains('第二版内容'));
    expect(list.first.actor?.displayName, '编辑者');
  });

  test('getEditHistory 遇到 403 时抛出而不是无限降级', () async {
    var calls = 0;
    ApiClient.instance.httpClient = MockClient((req) async {
      calls++;
      return http.Response(
        jsonEncode({
          'errors': [
            {'status': '403', 'code': 'permission_denied'}
          ]
        }),
        403,
        headers: {'content-type': 'application/json'},
      );
    });

    await expectLater(
      ForumService.instance.getEditHistory('1'),
      throwsA(isA<ApiException>()),
    );
    expect(calls, 1);
  });

  test('deletePost 发出 DELETE /posts/{id}', () async {
    String? method;
    Uri? seen;
    ApiClient.instance.httpClient = MockClient((req) async {
      method = req.method;
      seen = req.url;
      return http.Response('', 204);
    });

    await ForumService.instance.deletePost('12345');

    expect(method, 'DELETE');
    expect(seen?.path, endsWith('/api/posts/12345'));
  });

  test('楼层列表请求带上 warnings include', () async {
    Uri? seen;
    ApiClient.instance.httpClient = MockClient((req) async {
      seen = req.url;
      return http.Response(
        jsonEncode({'data': [], 'included': []}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    await ForumService.instance.getPosts('3919', limit: 5);

    expect(seen?.queryParameters['include'], contains('warnings'));
    expect(seen?.queryParameters['filter[discussion]'], '3919');
  });
}
