import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/services/app_state.dart';
import 'package:smart_teach_client/features/home/home_page.dart';
import 'package:smart_teach_client/widgets/discussion_card.dart';

/// 签到横幅不再是固定在标题栏下面的第二行：它应该跟着帖子列表一起滚走。
void main() {
  final fixture = File('test/fixtures/home_discussions.json')
      .readAsStringSync();

  setUp(() {
    ApiClient.instance.httpClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/discussions')) {
        return http.Response.bytes(
          utf8.encode(fixture),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      if (path == '/api' || path.endsWith('/api')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'data': {
              'type': 'forums',
              'id': '1',
              'attributes': {
                'title': '智教联盟论坛',
                'allowCheckIn': true,
                'actor': {
                  'type': 'users',
                  'id': '7',
                  'attributes': {
                    'username': 'hurui',
                    'displayName': 'hurui',
                    'canCheckin': true,
                    'canCheckinContinuous': true,
                    'totalContinuousCheckIn': 3,
                  },
                },
              },
            },
            'included': [],
          })),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response.bytes(
        utf8.encode('{"data":[]}'),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
  });

  testWidgets('签到横幅随列表滚动：上滑后让出屏幕，标题栏仍固定', (tester) async {
    tester.binding.window.physicalSizeTestValue = const Size(390, 844);
    tester.binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(tester.binding.window.clearPhysicalSizeTestValue);
    addTearDown(tester.binding.window.clearDevicePixelRatioTestValue);

    SharedPreferences.setMockInitialValues({
      'auth_token': 't',
      'auth_user_id': '7',
      'auth_username': 'hurui',
      'auth_display_name': 'hurui',
    });
    final auth = AuthState();
    final settings = SettingsState();
    await Future.wait([auth.load(), settings.load()]);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: settings),
        ],
        child: const MaterialApp(home: HomePage()),
      ),
    );
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final bannerText = find.text('签到领积分 +5', skipOffstage: false);
    expect(bannerText, findsOneWidget);
    expect(find.byType(DiscussionCard), findsWidgets);
    final before = tester.getTopLeft(bannerText).dy;

    // 在真实列表上拖，而不是直接改控制器：走用户实际的滚动路径。
    await tester.drag(
      find.byType(DiscussionCard).first,
      const Offset(0, -320),
    );
    await tester.pumpAndSettle();

    final after = tester.getTopLeft(bannerText).dy;
    expect(after, lessThan(before - 120),
        reason: '横幅要跟着内容向上滚，而不是钉在标题栏下面');

    // 标题栏仍然在顶部，没被一起滚走。
    final title = tester.getTopLeft(find.text('智教联盟论坛'));
    expect(title.dy, greaterThanOrEqualTo(0));
    expect(title.dy, lessThan(80));
    expect(tester.takeException(), isNull);
  });
}
