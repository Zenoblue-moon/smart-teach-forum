import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/services/forum_service.dart';

http.Response _tagsResponse() => http.Response(
      jsonEncode({
        'data': [
          {
            'type': 'tags',
            'id': '1',
            'attributes': {'name': '测试板块', 'slug': 'test'}
          }
        ]
      }),
      200,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  final service = ForumService.instance;

  setUp(service.resetTagCacheForTest);
  tearDown(() {
    service.resetTagCacheForTest();
    ApiClient.instance.httpClient = http.Client();
  });

  test('并发标签请求合并为一次，后续调用命中缓存', () async {
    final response = Completer<http.Response>();
    var calls = 0;
    ApiClient.instance.httpClient = MockClient((_) async {
      calls++;
      return response.future;
    });

    final first = service.getTags();
    final second = service.getTags();
    response.complete(_tagsResponse());
    expect((await first).single.name, '测试板块');
    expect((await second).single.name, '测试板块');
    expect(calls, 1);

    await service.getTags();
    expect(calls, 1);
  });

  test('刷新失败时回退到上次成功的标签数据', () async {
    var calls = 0;
    ApiClient.instance.httpClient = MockClient((_) async {
      calls++;
      if (calls == 1) return _tagsResponse();
      throw TimeoutException('模拟 /tags 超时');
    });

    await service.getTags();
    final stale = await service.getTags(refresh: true);
    expect(stale.single.name, '测试板块');
    expect(calls, 2);
  });
}
