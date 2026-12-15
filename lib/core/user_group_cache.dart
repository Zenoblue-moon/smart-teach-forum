import 'package:flutter/foundation.dart';

import 'models.dart';
import 'services/forum_service.dart';
import './logger.dart';

/// 用户组缓存。
///
/// 列表接口拿不到 `groups`：Flarum 不接受 `include=user.groups` 的嵌套
/// include，只有 `/users/{id}?include=groups` 才带得回来。而头像框和身份
/// 标签都依赖组色，所以这里做两件事：
///
/// 1. 用户主页 / 我的页拉到完整用户后记下其主组；
/// 2. 列表里遇到 staff（站长、管理员）时补拉一次，让帖子里和主页上的框
///    是同一个颜色，不至于「主页有框、列表没框」。
///
/// 变化时通知监听者，[UserAvatar] 会自动重绘。
class UserGroupCache extends ChangeNotifier {
  UserGroupCache._();

  static final UserGroupCache instance = UserGroupCache._();

  final Map<String, UserGroup> _byUser = {};
  final Set<String> _requested = {};
  bool _warming = false;

  UserGroup? groupOf(String userId) => _byUser[userId];

  /// 记下某个用户的主组（来自带 include 的完整用户对象）。
  void remember(ForumUser user) {
    final group = user.primaryGroup;
    if (user.id.isEmpty || group == null) return;
    final old = _byUser[user.id];
    if (old != null &&
        old.id == group.id &&
        old.colorValue == group.colorValue &&
        old.name == group.name) {
      return;
    }
    _byUser[user.id] = group;
    notifyListeners();
  }

  /// 给列表里的 staff 用户补拉组信息。
  ///
  /// 普通用户不发请求：一页里 staff 一般只有一两个，补拉成本可控；而给每个
  /// 作者都拉一次会让滑动列表变成请求风暴。
  Future<void> warmUp(Iterable<ForumUser?> users) async {
    if (_warming) return;
    final todo = <ForumUser>[];
    for (final u in users) {
      if (u == null || u.id.isEmpty) continue;
      if (!u.staffBadge) continue;
      if (_byUser.containsKey(u.id) || _requested.contains(u.id)) continue;
      todo.add(u);
    }
    if (todo.isEmpty) return;

    _warming = true;
    try {
      for (final u in todo.take(4)) {
        _requested.add(u.id);
        try {
          final full = await ForumService.instance.getUser(u.id);
          if (full != null) remember(full);
        } catch (e, s) {
          AppLogger.instance.swallow('user_group_cache', 'warmUp', e, s);
          // 网络失败就跳过，下次滑动还会再试。
        }
      }
    } finally {
      _warming = false;
    }
  }

  @visibleForTesting
  void clear() {
    _byUser.clear();
    _requested.clear();
    _warming = false;
  }
}
