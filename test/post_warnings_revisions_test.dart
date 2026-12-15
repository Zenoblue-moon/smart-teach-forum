import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/models.dart';

Map<String, dynamic> _user(String id, String name) => {
      'type': 'users',
      'id': id,
      'attributes': {'username': name, 'displayName': name},
    };

Map<String, dynamic> _warning(
  String id, {
  int strikes = 1,
  String comment = '<p>刷屏</p>',
  bool hidden = false,
  String addedBy = '9',
}) =>
    {
      'type': 'warnings',
      'id': id,
      'attributes': {
        'userId': '1',
        'strikes': strikes,
        'public_comment': comment,
        'createdAt': '2026-12-01T10:00:00+00:00',
        'hiddenAt': hidden ? '2026-12-02T10:00:00+00:00' : null,
      },
      'relationships': {
        'addedByUser': {
          'data': {'type': 'users', 'id': addedBy}
        },
        'warnedUser': {
          'data': {'type': 'users', 'id': '1'}
        },
      },
    };

void main() {
  group('Post 的站务警告', () {
    test('解析 warnings 关系，并过滤掉已撤销的警告', () {
      final doc = ApiDocument({
        'data': {
          'type': 'posts',
          'id': '10',
          'attributes': {
            'number': 2,
            'contentHtml': '<p>hi</p>',
          },
          'relationships': {
            'user': {
              'data': {'type': 'users', 'id': '1'}
            },
            'warnings': {
              'data': [
                {'type': 'warnings', 'id': '100'},
                {'type': 'warnings', 'id': '101'},
              ]
            },
          },
        },
        'included': [
          _user('1', '作者'),
          _user('9', '管理员'),
          _warning('100', strikes: 3, comment: '<p>连续刷屏</p>'),
          _warning('101', strikes: 5, hidden: true),
        ],
      })..indexIncluded();

      final post = Post.fromJson(doc.data!, doc);
      expect(post.warnings.length, 1);
      expect(post.warnings.first.id, '100');
      expect(post.warnings.first.strikes, 3);
      expect(post.warnings.first.publicComment, contains('连续刷屏'));
      expect(post.warnings.first.addedByUser?.displayName, '管理员');
    });

    test('未登录 / 无权限时服务端不返回 warnings，解析为空列表', () {
      final doc = ApiDocument({
        'data': {
          'type': 'posts',
          'id': '11',
          'attributes': {'number': 1, 'contentHtml': '<p>hi</p>'},
          'relationships': {
            'user': {
              'data': {'type': 'users', 'id': '1'}
            },
          },
        },
        'included': [_user('1', '作者')],
      })..indexIncluded();

      final post = Post.fromJson(doc.data!, doc);
      expect(post.warnings, isEmpty);
    });
  });

  group('Post 的编辑历史标记', () {
    test('读取 revisionCount / canViewEditHistory / canDelete', () {
      final doc = ApiDocument({
        'data': {
          'type': 'posts',
          'id': '12',
          'attributes': {
            'number': 3,
            'revisionCount': 4,
            'canViewEditHistory': true,
            'canDeleteEditHistory': false,
            'canDelete': true,
          },
        },
      })..indexIncluded();

      final post = Post.fromJson(doc.data!, doc);
      expect(post.revisionCount, 4);
      expect(post.canViewEditHistory, isTrue);
      expect(post.canDeleteEditHistory, isFalse);
      expect(post.canDelete, isTrue);
    });

    test('缺少字段时按 0 / false 兜底', () {
      final doc = ApiDocument({
        'data': {'type': 'posts', 'id': '13', 'attributes': {}},
      })..indexIncluded();

      final post = Post.fromJson(doc.data!, doc);
      expect(post.revisionCount, 0);
      expect(post.canViewEditHistory, isFalse);
      expect(post.canDelete, isFalse);
    });
  });

  group('PostRevision 解析', () {
    test('版本号、预览 HTML 与编辑者', () {
      final doc = ApiDocument({
        'data': {
          'type': 'diff',
          'id': '501',
          'attributes': {
            'revision': 2,
            'createdAt': '2026-12-01T12:00:00+00:00',
            'previewHtml': '<p>第二版</p>',
            'combinedHtml': '<p>diff</p>',
          },
          'relationships': {
            'actor': {
              'data': {'type': 'users', 'id': '2'}
            },
          },
        },
        'included': [_user('2', '编辑者')],
      })..indexIncluded();

      final rev = PostRevision.fromJson(doc.data!, doc);
      expect(rev.revision, 2);
      expect(rev.previewHtml, contains('第二版'));
      expect(rev.actor?.displayName, '编辑者');
      expect(rev.isDeleted, isFalse);
      expect(rev.isRollbacked, isFalse);
    });

    test('已删除的版本记录', () {
      final doc = ApiDocument({
        'data': {
          'type': 'diff',
          'id': '502',
          'attributes': {
            'revision': 1,
            'deletedAt': '2026-12-02T12:00:00+00:00',
            'previewHtml': '',
          },
        },
      })..indexIncluded();

      final rev = PostRevision.fromJson(doc.data!, doc);
      expect(rev.isDeleted, isTrue);
      expect(rev.previewHtml, isEmpty);
    });
  });
}
