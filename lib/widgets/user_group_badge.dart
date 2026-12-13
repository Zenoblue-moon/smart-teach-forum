import 'package:flutter/material.dart';

import '../core/models.dart';

/// FontAwesome class（`fas fa-wrench`）→ Material 图标。
///
/// 站点用 FA 表达身份：扳手=管理、沙发=站长、盾牌=版主。换成 Material 图标
/// 至少能保住语义，不至于显示成方框。
IconData userGroupIcon(String faClass) {
  final v = faClass.toLowerCase();
  if (v.contains('wrench') || v.contains('tools')) return Icons.build_rounded;
  if (v.contains('couch') || v.contains('chair')) return Icons.weekend_rounded;
  if (v.contains('shield')) return Icons.shield_rounded;
  if (v.contains('crown')) return Icons.workspace_premium_rounded;
  if (v.contains('user-tie') || v.contains('user-secret')) {
    return Icons.badge_rounded;
  }
  if (v.contains('graduation')) return Icons.school_rounded;
  if (v.contains('code')) return Icons.code_rounded;
  if (v.contains('pen') || v.contains('edit')) return Icons.edit_rounded;
  if (v.contains('star')) return Icons.star_rounded;
  if (v.contains('comment') || v.contains('message')) {
    return Icons.forum_rounded;
  }
  if (v.contains('bolt') || v.contains('flash')) return Icons.bolt_rounded;
  if (v.contains('heart')) return Icons.favorite_rounded;
  return Icons.verified_rounded;
}

/// 用户组色；组没有配颜色时退回站点主色。
///
/// 站点给「副版主」配的是 `#0001b0`，深色背景上几乎读不出来。这里在深色
/// 主题下把过暗的组色按 HSL 提亮到可读区间，浅色主题保持站点原色不变。
Color userGroupColor(UserGroup group, ColorScheme scheme) {
  final raw = group.color ?? scheme.primary;
  if (scheme.brightness != Brightness.dark) return raw;
  final hsl = HSLColor.fromColor(raw);
  // 低于 0.55 的亮度在 #141614 背景上对比度不够，统一抬到 0.62。
  if (hsl.lightness >= 0.55) return raw;
  return hsl.withLightness(0.62).withSaturation(hsl.saturation * 0.85).toColor();
}

/// 组身份胶囊：`图标 + 组名`，底色是组色的 12%，描边 30%。
///
/// 用户主页的名字下面、名片右侧都用它，保证身份标识看起来是同一套东西。
class UserGroupChip extends StatelessWidget {
  const UserGroupChip({
    Key? key,
    required this.group,
    this.compact = false,
  }) : super(key: key);

  final UserGroup group;

  /// 紧凑模式只画图标，用在名字右侧。
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = userGroupColor(group, scheme);
    final icon = userGroupIcon(group.icon);

    if (compact) {
      return Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: color.withOpacity(0.16),
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 13, color: color),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            group.name,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

/// 「站长」这类站点身份徽章（fof/badges 的 staff badge）。
class StaffBadgeChip extends StatelessWidget {
  const StaffBadgeChip({Key? key, this.label = '站长'}) : super(key: key);

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.primary.withOpacity(0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.workspace_premium_rounded, size: 12, color: scheme.primary),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: scheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
