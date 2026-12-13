import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/services/image_cache.dart';
import '../core/user_group_cache.dart';
import '../core/utils.dart';
import 'user_group_badge.dart' show userGroupIcon;

/// 用户头像，支持缓存、加载占位、按用户组画头像框与身份角标。
///
/// 头像框与角标都是**全局统一**的：颜色、图标只取决于用户的主组（管理员
/// 扳手、站长沙发……），楼层、首页卡片、用户主页、我的页、通知页用的都是这
/// 一份实现。框画在头像内部（2px 内衬），不改变头像外径；角标压在头像右下
/// 角，尺寸随头像半径缩放，所以加上去也不会把已有布局顶歪。
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    Key? key,
    required this.user,
    this.radius = 18,
    this.showGroupBadge = true,
  }) : super(key: key);

  final ForumUser user;
  final double radius;

  /// 是否在头像右下角画身份角标。
  ///
  /// 首页卡片空间紧、且已经有板块/AI 标签，调用处会传 false；其余位置默认
  /// 显示，保证「管理员 / 版主」在除首页外都能一眼看到。
  final bool showGroupBadge;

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
          final avatar = Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: frame,
            ),
            padding: EdgeInsets.all(frame == null ? 0 : 2),
            child: ClipOval(child: image),
          );

          if (!showGroupBadge || group == null) return avatar;

          // 角标跟着头像缩放：radius 15 时约 13px，用户页 26 时约 22px。
          final badge = (size * 0.44).clamp(12.0, 24.0);
          final badgeColor = frame ?? colorScheme.primary;
          final onBadge = badgeColor.computeLuminance() > 0.55
              ? Colors.black87
              : Colors.white;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              Positioned(
                right: -0.5,
                bottom: -0.5,
                child: Container(
                  key: const ValueKey('avatar-group-badge'),
                  width: badge,
                  height: badge,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                    // 用页面底色描一圈，角标和头像之间才有「贴上去」的分界。
                    border: Border.all(color: colorScheme.surface, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    userGroupIcon(group.icon),
                    size: badge * 0.56,
                    color: onBadge,
                  ),
                ),
              ),
            ],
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
