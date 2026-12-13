import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/utils.dart';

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
  }) : super(key: key);

  final ForumUser user;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final url = resolveAssetUrl(user.avatarUrl);
    final scheme = Theme.of(context).colorScheme;

    if (url.isNotEmpty) {
      return ClipOval(
        child: CachedNetworkImage(
          imageUrl: url,
          width: radius * 2,
          height: radius * 2,
          fit: BoxFit.cover,
          placeholder: (_, __) => _fallback(scheme),
          errorWidget: (_, __, ___) => _fallback(scheme),
        ),
      );
    }

    return _fallback(scheme);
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
