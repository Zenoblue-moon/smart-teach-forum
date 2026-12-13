import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/widgets/discussion_card.dart';
import 'package:smart_teach_client/widgets/tag_chip.dart';

/// 底栏宽度分配：带 AI 标的帖子在 360 宽屏上也不能把主版名截掉。
///
/// 以前的算法是 130 + 34 的硬编码预留，360 宽时只剩 60px 给板块，
/// 「综合辅助工具」被截成「综合辅…」。现在按实际字号量，剩下的都给板块。
void main() {
  // 测试环境默认是 Ahem（每个字符都按字号宽），数字会比真机宽一倍，
  // 会把底栏预算算崩。这里挂上真实字体，测量结果才和手机上一致。
  setUpAll(() async {
    final file = File('/usr/share/fonts/opentype/noto/NotoSansCJK-Regular.ttc');
    if (!file.existsSync()) return;
    final loader = FontLoader('Roboto')
      ..addFont(Future<ByteData>.value(
        ByteData.sublistView(file.readAsBytesSync()),
      ));
    await loader.load();
  });

  ApiDocument doc() => ApiDocument(<String, dynamic>{
        'data': <String, dynamic>{},
        'included': <dynamic>[
          <String, dynamic>{
            'type': 'users',
            'id': '7',
            'attributes': <String, dynamic>{
              'username': 'hurui',
              'displayName': 'hurui',
            },
          },
          <String, dynamic>{
            'type': 'tags',
            'id': '1',
            'attributes': <String, dynamic>{
              'name': '综合辅助工具',
              'slug': 'tools',
              'color': '#3b82f6',
              'isChild': false,
            },
          },
          <String, dynamic>{
            'type': 'tags',
            'id': '9',
            'attributes': <String, dynamic>{
              'name': 'AI生成',
              'slug': 'ai-generate',
              'isChild': false,
            },
          },
        ],
      })
        ..indexIncluded();

  Discussion discussion(
    ApiDocument doc, {
    String author = 'hurui',
    int comments = 128,
    int views = 4821,
  }) {
    (doc.raw['included'] as List)[0]['attributes']['displayName'] = author;
    return Discussion.fromJson(<String, dynamic>{
      'id': '1',
      'attributes': <String, dynamic>{
        'title': '首页卡片标题',
        'commentCount': comments,
        'views': views,
        'createdAt': '2026-12-01T00:00:00+00:00',
        'lastPostedAt': '2026-12-12T00:00:00+00:00',
        'canReply': true,
      },
      'relationships': <String, dynamic>{
        'user': <String, dynamic>{
          'data': <String, dynamic>{'type': 'users', 'id': '7'},
        },
        'tags': <String, dynamic>{
          'data': <dynamic>[
            <String, dynamic>{'type': 'tags', 'id': '1'},
            <String, dynamic>{'type': 'tags', 'id': '9'},
          ],
        },
      },
    }, doc);
  }

  double naturalWidth(String text, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      maxLines: 1,
      textDirection: TextDirection.ltr,
    )..layout();
    return painter.width;
  }

  Future<void> pumpCard(
    WidgetTester tester,
    Discussion d, {
    double width = 360,
  }) async {
    tester.binding.window.physicalSizeTestValue = Size(width, 800);
    tester.binding.window.devicePixelRatioTestValue = 1.0;
    addTearDown(tester.binding.window.clearPhysicalSizeTestValue);
    addTearDown(tester.binding.window.clearDevicePixelRatioTestValue);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DiscussionCard(
            discussion: d,
            onTap: () {},
            onAuthorTap: () {},
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('360 宽 + AI 标：主版「综合辅助工具」完整显示', (tester) async {
    final d = discussion(doc());
    await pumpCard(tester, d, width: 360);

    // AI 标在（机器人图标），主版也在
    expect(find.byType(TagChip), findsNWidgets(2));

    final board = find.text('综合辅助工具');
    expect(board, findsOneWidget);

    final para = tester.renderObject<RenderParagraph>(board);
    final natural = naturalWidth(
      '综合辅助工具',
      const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
    );
    expect(para.size.width, greaterThanOrEqualTo(natural - 0.5),
        reason: '主版名不能被省略号吃掉');

    final chip = tester.getRect(
      find.ancestor(of: board, matching: find.byType(TagChip)),
    );
    // 六个汉字 + 左右内边距，完整画出来至少 80px。
    expect(chip.width, greaterThan(80));
    expect(chip.right, lessThanOrEqualTo(360));
    expect(tester.takeException(), isNull);
  });

  testWidgets('390 宽 + 长数字 + AI 标：板块不缩水', (tester) async {
    final d = discussion(doc(), comments: 9999, views: 123456);
    await pumpCard(tester, d, width: 390);

    final board = find.text('综合辅助工具');
    final para = tester.renderObject<RenderParagraph>(board);
    final natural = naturalWidth(
      '综合辅助工具',
      const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
    );
    expect(para.size.width, greaterThanOrEqualTo(natural - 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('名字超长时让名字省略，板块仍然完整', (tester) async {
    final d = discussion(doc(), author: 'a-very-very-long-display-name-2026');
    await pumpCard(tester, d, width: 360);

    final board = find.text('综合辅助工具');
    final boardPara = tester.renderObject<RenderParagraph>(board);
    final boardNatural = naturalWidth(
      '综合辅助工具',
      const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
    );
    expect(boardPara.size.width, greaterThanOrEqualTo(boardNatural - 0.5),
        reason: '优先保证板块完整');

    const longName = 'a-very-very-long-display-name-2026';
    final namePara = tester.renderObject<RenderParagraph>(
      find.text(longName),
    );
    final nameNatural = naturalWidth(
      longName,
      const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
    );
    expect(namePara.size.width, lessThan(nameNatural - 1),
        reason: '名字放不下才省略');
    expect(tester.takeException(), isNull);
  });
}
