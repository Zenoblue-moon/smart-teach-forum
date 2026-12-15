import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/utils.dart';
import 'user_group_badge.dart';

/// 用户头像，支持缓存、加载占位。
///
/// 与网页版（Flarum `.Avatar`）一致：有头像就直接显示圆形头像，不画任何
/// 身份框；没有头像时用「主组颜色背景 + 白色首字母」占位，无组色则退回
/// 主题色。
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    Key? key,
    required this.user,
    this.radius = 18,
    this.showGroupRing = false,
  }) : super(key: key);

  final ForumUser user;
  final double radius;

  /// 是否给有身份的用户画一圈组色外环。
  ///
  /// 网页版的 `.PostUser-avatar` 是所有人统一的 3px 白边，看不出身份；
  /// 这里按用户组给色环，只有管理员/版主这类有显式组色的用户才有。
  /// 默认关闭，避免每个列表项都多一层绘制。
  final bool showGroupRing;

  @override
  Widget build(BuildContext context) {
    final url = resolveAssetUrl(user.avatarUrl);
    final scheme = Theme.of(context).colorScheme;

    final inner = url.isNotEmpty
        ? ClipOval(
            child: CachedNetworkImage(
              imageUrl: url,
              width: radius * 2,
              height: radius * 2,
              fit: BoxFit.cover,
              placeholder: (_, __) => _fallback(scheme),
              errorWidget: (_, __, ___) => _fallback(scheme),
            ),
          )
        : _fallback(scheme);

    if (!showGroupRing) return inner;

    // 只有配了颜色的组才画环：普通用户没有组色，加了反而人人都是彩圈。
    final group = user.primaryGroup;
    final ring = group?.color;
    if (ring == null) return inner;

    final width = radius >= 20 ? 2.5 : 2.0;
    return Container(
      padding: EdgeInsets.all(width),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: userGroupColor(group!, scheme),
          width: width,
        ),
      ),
      child: inner,
    );
  }

  Widget _fallback(ColorScheme scheme) {
    final initial = user.displayName.isNotEmpty
        ? user.displayName.characters.first.toUpperCase()
        : '?';
    // 照网页版：背景色用主组颜色（无组色退回主题色），首字母白色、字号=半径。
    final bg = user.primaryGroup?.color ?? scheme.primary;
    return Container(
      width: radius * 2,
      height: radius * 2,
      decoration: BoxDecoration(shape: BoxShape.circle, color: bg),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.normal,
          fontSize: radius,
        ),
      ),
    );
  }
}
