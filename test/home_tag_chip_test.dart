import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_teach_client/core/api_client.dart';
import 'package:smart_teach_client/core/card_prefs.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/core/services/app_state.dart';
import 'package:smart_teach_client/features/home/home_page.dart';
import 'package:smart_teach_client/widgets/discussion_card.dart';
import 'package:smart_teach_client/widgets/tag_chip.dart';
import 'package:smart_teach_client/widgets/user_avatar.dart';

/// 用真实接口抓下来的 /discussions 响应喂给首页，验证「板块胶囊一定看得见」。
void main() {
  final fixture =
      File('test/fixtures/home_discussions.json').readAsStringSync();

  setUp(() {
    ApiClient.instance.httpClient = MockClient((request) async {
      final path = request.url.path;
      if (path.endsWith('/discussions')) {
        return http.Response.bytes(utf8.encode(fixture), 200, headers: {
          'content-type': 'application/json; charset=utf-8',
        });
      }
      // 其它接口（签到、通知等）一律给空文档
      return http.Response.bytes(
        utf8.encode('{"data":[]}'),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    });
  });

  Future<void> pumpHome(WidgetTester tester, SettingsState settings) async {
    tester.binding.window.physicalSizeTestValue = const Size(390, 844);
    tester.binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(tester.binding.window.clearPhysicalSizeTestValue);
    addTearDown(tester.binding.window.clearDevicePixelRatioTestValue);

    SharedPreferences.setMockInitialValues({});
    final auth = AuthState();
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
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }
  }

  testWidgets('首页卡片一定会画出板块胶囊（名字后方）', (tester) async {
    final settings = SettingsState();
    await pumpHome(tester, settings);

    // ignore: avoid_print
    print('cards=${find.byType(DiscussionCard).evaluate().length} '
        'spinner=${find.byType(CircularProgressIndicator).evaluate().length} '
        'texts=${tester.widgetList<Text>(find.byType(Text)).map((t) => t.data).where((d) => d != null).take(12).toList()} '
        'err=${tester.takeException()}');
    expect(find.byType(DiscussionCard), findsWidgets);
    final chips = tester.widgetList<TagChip>(find.byType(TagChip)).toList();
    expect(chips, isNotEmpty, reason: '首页卡片必须画出板块胶囊');

    // 胶囊在卡片范围内，没被挤出屏幕
    final rect = tester.getRect(find.byType(TagChip).first);
    expect(rect.left, greaterThanOrEqualTo(0));
    expect(rect.right, lessThanOrEqualTo(390));
    expect(tester.takeException(), isNull);
  });

  testWidgets('名字后的板块用官方全名，不再缩写', (tester) async {
    // 直接渲染带「问题求助专区」板块的帖子卡片：历史上这里被缩成「问题求助」。
    final raw = jsonDecode(fixture) as Map<String, dynamic>;
    final doc = ApiDocument(raw)..indexIncluded();
    final item = (raw['data'] as List)[3] as Map<String, dynamic>;
    final discussion = Discussion.fromJson(item, doc);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DiscussionCard(
          discussion: discussion,
          showTags: true,
          tagPosition: CardTagPosition.afterAuthor,
          onTap: () {},
        ),
      ),
    ));

    expect(find.text('问题求助专区'), findsWidgets);
    expect(find.text('问题求助'), findsNothing);

    final chip = find.ancestor(
      of: find.text('问题求助专区').first,
      matching: find.byType(TagChip),
    );
    expect(chip, findsOneWidget);

    final rect = tester.getRect(chip);
    // 六个汉字 + 左右内边距，完整画出来约 84px；被省略会明显更窄。
    expect(rect.width, greaterThan(78), reason: '全名要完整画出来，不能被省略号吃掉');
    expect(tester.takeException(), isNull);
  });

  testWidgets('切到「标题上方」也在，且位置真的换了', (tester) async {
    final settings = SettingsState();
    await pumpHome(tester, settings);

    final before = tester.getRect(find.byType(TagChip).first);

    await settings.setCardTagPosition(CardTagPosition.aboveTitle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final chips = tester.widgetList<TagChip>(find.byType(TagChip));
    expect(chips, isNotEmpty, reason: '切到标题上方后胶囊不能消失');

    final after = tester.getRect(find.byType(TagChip).first);
    // 作者行置顶后，板块从作者行右侧挪到标题上方，位置必须真实变化。
    expect(after.top, isNot(before.top), reason: '切换显示位置后胶囊位置应改变');
  });

  testWidgets('关掉开关才不显示（开关为开时必须显示）', (tester) async {
    final settings = SettingsState();
    await pumpHome(tester, settings);

    expect(find.byType(TagChip), findsWidgets);

    await settings.setShowDiscussionTags(false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(TagChip), findsNothing);
  });

  testWidgets('挂子版的帖子：右下角显示全部标签，标题上方放完整两级', (tester) async {
    final settings = SettingsState();
    await pumpHome(tester, settings);

    List<String> labels() => tester
        .widgetList<TagChip>(find.byType(TagChip))
        .map((c) => c.label ?? c.tag.name)
        .toList();

    // 3939 同时挂了「综合辅助工具」（主版）和「莫宁岛」（子版）。
    // 默认右下角：主版、子版两个胶囊都显示，不折叠、不丢子版。
    expect(labels(), contains('综合辅助工具'));
    expect(labels(), contains('莫宁岛'));
    expect(find.text('›'), findsNothing);
    expect(tester.takeException(), isNull);

    // 切到标题上方：完整两级都在，中间用 › 分隔
    await settings.setCardTagPosition(CardTagPosition.aboveTitle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(labels(), contains('综合辅助工具'));
    expect(labels(), contains('莫宁岛'));
    expect(find.text('›'), findsOneWidget);

    for (var i = 0; i < find.byType(TagChip).evaluate().length; i++) {
      final r = tester.getRect(find.byType(TagChip).at(i));
      expect(r.right, lessThanOrEqualTo(390), reason: '胶囊不能被挤出屏幕');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('板块与浏览量一起靠右，名字放得下就完整显示', (tester) async {
    final settings = SettingsState();
    await pumpHome(tester, settings);

    final card = tester.getRect(find.byType(DiscussionCard).first);
    final chip = tester.getRect(find.byType(TagChip).first);

    // 板块不再贴着名字，而是跟数据组一起靠右
    expect(card.right - chip.right, lessThan(140), reason: '板块要紧挨数据组');
    final name0 = tester.getRect(find.text('HeyCrab3').first);
    expect(chip.left, greaterThan(name0.left + 80), reason: '板块应远离名字、跟着数据组靠右');

    // 名字后面不再被板块抢空间，HeyCrab3 应该完整显示
    final name = tester.getRect(find.text('HeyCrab3').first);
    expect(name.width, greaterThan(60), reason: '名字能放下就不该被省略');
    expect(tester.takeException(), isNull);
  });

  testWidgets('作者块：头像居左，名字在上、时间紧贴其下，数据在底部', (tester) async {
    final settings = SettingsState();
    await pumpHome(tester, settings);

    final card = tester.getRect(find.byType(DiscussionCard).first);
    final name = tester.getRect(find.text('HeyCrab3').first);
    final time = tester.getRect(find.byKey(const ValueKey('card-time')).first);
    final avatar = tester.getRect(find.descendant(
      of: find.byType(DiscussionCard).first,
      matching: find.byType(UserAvatar),
    ));

    // 头像在名字左侧，且比名字块更高（两块信息垂直居中对着头像）
    expect(avatar.right, lessThan(name.left));
    expect(avatar.height, greaterThan(name.height));

    // 时间在名字正下方，左边缘与名字对齐，间距很紧
    expect((time.left - name.left).abs(), lessThan(1.5),
        reason: 'time=${time.left} name=${name.left}');
    expect(time.top, greaterThanOrEqualTo(name.bottom - 0.5));
    expect(time.top - name.bottom, lessThan(6), reason: '时间要紧贴名字');
    expect(time.bottom, lessThan(card.bottom));

    // 互动数据在作者块下方的独立一行：回复数在左、浏览量在其右。
    final comment =
        tester.getRect(find.byIcon(Icons.chat_bubble_outlined).first);
    final views = tester.getRect(find.byIcon(Icons.visibility_outlined).first);
    expect(comment.top, greaterThan(name.bottom), reason: '数据行在作者块下方');
    expect(views.left, greaterThan(comment.right - 0.5), reason: '浏览量在回复数右侧');
    expect(comment.bottom, lessThanOrEqualTo(card.bottom + 0.5));
    expect(tester.takeException(), isNull);
  });
}
