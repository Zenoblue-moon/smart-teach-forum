import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/services/image_cache.dart';
import '../core/user_group_cache.dart';
import '../core/utils.dart';

/// 用户头像，支持缓存、加载占位、按用户组画头像框。
///
/// 头像框是**全局统一**的：颜色只取决于用户的主组（管理员红、站长紫……），
/// 楼层、首页卡片、用户主页、我的页、通知页用的都是这一份实现。框画在头像
/// 内部（2px 内衬），不改变头像外径，所以加上框也不会把已有布局顶歪。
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
    final colorScheme = Theme.of(context).colorScheme;
    final size = radius * 2;

    Widget child;
    if (url.isNotEmpty) {
      child = CachedNetworkImage(
        imageUrl: url,
        cacheManager: AppImageCache.manager,
        width: size,
        height: size,
        fit: BoxFit.cover,
        placeholder: (_, __) => _fallback(colorScheme, radius),
        errorWidget: (_, __, ___) => _fallback(colorScheme, radius),
      );
    } else {
      child = _fallback(colorScheme, radius);
    }

    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        // 组信息可能在打开用户主页后才补齐，补齐时头像框要跟着出现。
        animation: UserGroupCache.instance,
        builder: (context, image) {
          final group =
              user.primaryGroup ?? UserGroupCache.instance.groupOf(user.id);
          final frame = group?.color;
          return Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: frame,
            ),
            padding: EdgeInsets.all(frame == null ? 0 : 2),
            child: ClipOval(child: image),
          );
        },
        child: child,
      ),
    );
  }

  Widget _fallback(ColorScheme scheme, double radius) {
    final initial = user.displayName.isNotEmpty
        ? user.displayName.characters.first.toUpperCase()
        : '?';
    return Container(
      width: radius * 2,
      height: radius * 2,
      color: scheme.primary.withOpacity(0.15),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: scheme.primary,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.9,
        ),
      ),
    );
  }
}
