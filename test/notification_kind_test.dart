import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';

NotificationItem _item(String contentType) => NotificationItem.fromJson(
      {
        'type': 'notifications',
        'id': '1',
        'attributes': {'contentType': contentType, 'isRead': false},
      },
      ApiDocument({'data': <dynamic>[], 'included': <dynamic>[]}),
    );

void main() {
  group('通知分类', () {
    test('回复通知只认 newPost，不会被提及/点赞混进来', () {
      expect(_item('newPost').kind, 'reply');

      // 这三个都含 "post"，旧实现用 contains('post') 判断回复，
      // 导致「回复」标签下出现提及和点赞。
      expect(_item('postMentioned').kind, 'mention');
      expect(_item('userMentioned').kind, 'mention');
      expect(_item('postLiked').kind, 'like');
    });

    test('点赞与表情回应分成两个分类', () {
      expect(_item('postLiked').kind, 'like');
      // flarum/votes 的赞、踩也属于点赞，不能落到 other 导致列表漏通知。
      expect(_item('vote').kind, 'like');
      expect(_item('postVoted').kind, 'like');

      // 表情回应必须单独成类，不能再混进点赞。
      expect(_item('postReacted').kind, 'react');
    });

    test('未知类型不会误进任何分类', () {
      expect(_item('discussionRenamed').kind, 'other');
      expect(_item('').kind, 'other');
    });
  });
}
