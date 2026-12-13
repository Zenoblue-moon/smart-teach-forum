import 'package:flutter/material.dart';

/// 关注级别（ianm/follow-users）。
///
/// 与网页端「选择关注级别」弹窗完全一致，共三档：
/// - `follow`：关注，用户发新主题/回复时通知；
/// - `lurk`：默默关注，不接收通知；
/// - `unfollow`：不关注（服务端存 `null`）。
///
/// 接口：`PATCH /api/users/{id}`，属性名是 `followUsers`，值为
/// `"follow"` / `"lurk"` / `null`（对应 Flarum 前端 `user.save({followUsers})`）。
enum FollowLevel {
  follow('follow', '关注', '有新主题或回复时通知我', Icons.notifications_active_outlined),
  lurk('lurk', '默默关注', '只看动态，不接收通知', Icons.visibility_outlined),
  unfollow('unfollow', '不关注', '不再关注此用户', Icons.person_remove_outlined);

  const FollowLevel(this.value, this.label, this.description, this.icon);

  /// 接口里的取值；取消关注时传 null。
  final String value;
  final String label;
  final String description;
  final IconData icon;

  String? get apiValue => this == unfollow ? null : value;

  static FollowLevel fromApi(dynamic raw) {
    if (raw == true) return follow;
    final s = raw?.toString();
    if (s == 'lurk') return lurk;
    if (s == 'follow') return follow;
    return unfollow;
  }
}
