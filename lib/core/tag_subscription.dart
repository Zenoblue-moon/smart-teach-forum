import 'package:flutter/material.dart';

/// 板块关注状态（fof/follow-tags）。
///
/// 站点前端把这一组状态称为「关注设置」，五档语义：
/// 不关注 / 关注 / 密切关注 / 忽略 / 隐藏。
///
/// 服务端端点 `POST /api/tags/{id}/subscription` 只认
/// `follow`、`lurk`、`ignore`、`hide` 四个字符串，其余值（含 null）
/// 一律按「不关注」处理，即删除该用户的这条标签订阅记录。
enum TagSubscription {
  none(
    null,
    '不关注',
    '仅在被提及时通知我。',
    Icons.star_border_rounded,
  ),
  follow(
    'follow',
    '关注',
    '有新讨论时通知我。',
    Icons.star_rounded,
  ),
  lurk(
    'lurk',
    '密切关注',
    '有新讨论或新回复时都通知我。',
    Icons.visibility_rounded,
  ),
  ignore(
    'ignore',
    '忽略',
    '永不通知。',
    Icons.notifications_off_rounded,
  ),
  hide(
    'hide',
    '隐藏',
    '在「全部讨论」中隐藏此标签下的讨论。',
    Icons.visibility_off_rounded,
  );

  const TagSubscription(this.apiValue, this.label, this.description, this.icon);

  /// 提交给服务端的值；`null` 表示取消关注。
  final String? apiValue;

  final String label;
  final String description;
  final IconData icon;

  /// 是否处于某种「已设置」状态（不关注视为默认）。
  bool get isActive => this != TagSubscription.none;

  /// 把 `/api/tags` 返回的 `subscription` 字段转成枚举。
  ///
  /// 服务端还会出现 `not_follow` 这种历史值，一并按「不关注」处理。
  static TagSubscription fromApi(String? value) {
    for (final s in values) {
      if (s.apiValue != null && s.apiValue == value) return s;
    }
    return TagSubscription.none;
  }
}
