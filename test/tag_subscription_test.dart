import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';
import 'package:smart_teach_client/core/tag_subscription.dart';
import 'package:smart_teach_client/features/tags/tag_subscription_sheet.dart';

Tag _tag({String? subscription, String? parentId}) => Tag.fromJson({
      'id': '2',
      'attributes': {
        'name': 'ClassIsland',
        'slug': 'classisland',
        'color': '#00bfff',
        'subscription': subscription,
      },
      if (parentId != null)
        'relationships': {
          'parent': {
            'data': {'type': 'tags', 'id': parentId}
          }
        },
    });

void main() {
  group('TagSubscription 与服务端取值互转', () {
    test('四档关注状态映射正确', () {
      expect(TagSubscription.fromApi('follow'), TagSubscription.follow);
      expect(TagSubscription.fromApi('lurk'), TagSubscription.lurk);
      expect(TagSubscription.fromApi('ignore'), TagSubscription.ignore);
      expect(TagSubscription.fromApi('hide'), TagSubscription.hide);
    });

    test('null / not_follow 都按「不关注」处理', () {
      expect(TagSubscription.fromApi(null), TagSubscription.none);
      expect(TagSubscription.fromApi('not_follow'), TagSubscription.none);
      expect(TagSubscription.none.apiValue, isNull);
    });

    test('提交值只有四档，取消关注提交 null', () {
      expect(TagSubscription.follow.apiValue, 'follow');
      expect(TagSubscription.lurk.apiValue, 'lurk');
      expect(TagSubscription.ignore.apiValue, 'ignore');
      expect(TagSubscription.hide.apiValue, 'hide');
      expect(TagSubscription.none.isActive, isFalse);
      expect(TagSubscription.hide.isActive, isTrue);
    });
  });

  group('Tag 的关注状态', () {
    test('解析 subscription，并识别隐藏', () {
      expect(_tag(subscription: 'hide').isHiding, isTrue);
      expect(_tag(subscription: 'follow').isHiding, isFalse);
      expect(_tag().subscription, isNull);
    });

    test('本地更新状态时保留父子关系', () {
      final child = _tag(parentId: '9');
      final updated = child.copyWithSubscription('hide');
      expect(updated.subscription, 'hide');
      expect(updated.isHiding, isTrue);
      expect(updated.parentId, '9');
      expect(updated.name, 'ClassIsland');
    });
  });

  group('关注设置弹窗', () {
    testWidgets('五档选项与说明齐全，并回显当前状态', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showTagSubscriptionSheet(
                  context,
                  _tag(subscription: 'lurk'),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('ClassIsland 的关注设置'), findsOneWidget);
      for (final option in TagSubscription.values) {
        expect(find.text(option.label), findsOneWidget);
      }
      expect(find.text('有新讨论或新回复时都通知我。'), findsOneWidget);
      expect(find.text('在「全部讨论」中隐藏此标签下的讨论。'), findsOneWidget);
    });

    testWidgets('不改动直接确认，按原状态返回', (tester) async {
      TagSubscription? result;
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showTagSubscriptionSheet(
                    context,
                    _tag(subscription: 'hide'),
                  );
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认关注设置'));
      await tester.pumpAndSettle();

      expect(result, TagSubscription.hide);
      expect(find.text('确认关注设置'), findsNothing);
    });
  });
}
