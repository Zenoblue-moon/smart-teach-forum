import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:smart_teach_client/core/api_client.dart';

void main() {
  tearDown(() {
    ApiClient.instance.setSession(null, null);
    ApiClient.instance.setToken(null);
    ApiClient.instance.onSessionRefreshed = null;
  });

  test('csrf_token_mismatch 时同步换 Cookie + Token 并重试成功', () async {
    var patchCount = 0;
    final sentCookies = <String>[];
    final sentTokens = <String>[];

    final mock = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response('{"data":{}}', 200, headers: {
          'x-csrf-token': 'new-token',
          'set-cookie':
              'flarum_session=new-session; Path=/; Secure; HttpOnly; SameSite=Lax',
        });
      }
      patchCount++;
      sentCookies.add(request.headers['Cookie'] ?? '');
      sentTokens.add(request.headers['X-CSRF-Token'] ?? '');
      if (patchCount == 1) {
        return http.Response(
          '{"errors":[{"status":"400","code":"csrf_token_mismatch"}]}',
          400,
        );
      }
      return http.Response('{"data":{"type":"posts","id":"1"}}', 200);
    });

    ApiClient.instance.httpClient = mock;
    ApiClient.instance.setSession('flarum_session=old-session', 'old-token');

    await ApiClient.instance.patch('/posts/1', body: {'data': {}});

    expect(patchCount, 2, reason: '应当自动重试一次');
    expect(sentTokens, ['old-token', 'new-token'],
        reason: '重试必须换上新会话的 CSRF Token');
    expect(sentCookies.first, contains('old-session'));
    expect(sentCookies.last, contains('new-session'));
    expect(sentCookies.last, isNot(contains('old-session')),
        reason: '服务端轮换后的 Cookie 必须覆盖旧的，否则 token 仍不配对');
  });

  test('Cookie 被轮换时通过回调持久化新会话', () async {
    String? savedCookie;
    String? savedToken;

    final mock = MockClient((request) async {
      if (request.method == 'GET') {
        return http.Response('{"data":{}}', 200, headers: {
          'x-csrf-token': 'fresh-token',
          'set-cookie': 'flarum_session=fresh-session; Path=/',
        });
      }
      return http.Response(
        '{"errors":[{"status":"400","code":"csrf_token_mismatch"}]}',
        400,
      );
    });

    ApiClient.instance.httpClient = mock;
    ApiClient.instance.onSessionRefreshed = (cookie, token) {
      savedCookie = cookie;
      savedToken = token;
    };
    ApiClient.instance.setSession('flarum_session=expired', 'stale-token');

    await expectLater(
      ApiClient.instance.patch('/posts/1', body: {'data': {}}),
      throwsA(isA<ApiException>()
          .having((e) => e.message, 'message', contains('重新登录'))),
    );

    expect(savedCookie, contains('fresh-session'));
    expect(savedToken, 'fresh-token');
  });
}
