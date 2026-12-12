import 'package:flutter/material.dart';

import '../core/card_prefs.dart';
import '../core/design_tokens.dart';
import '../core/models.dart';
import '../core/utils.dart';
import 'tag_chip.dart';
import 'user_avatar.dart';

/// 讨论列表卡片。
///
/// 视觉层级：状态/板块胶囊 → 标题（焦点）→ 两行摘要（辅助）→ 作者 + 数据 chip。
class DiscussionCard extends StatelessWidget {
  const DiscussionCard({
    Key? key,
    required this.discussion,
    required this.onTap,
    this.onAuthorTap,
    this.onTagTap,
    this.showTags = true,
    this.tagPosition = CardTagPosition.afterAuthor,
    this.showSummary = true,
  }) : super(key: key);

  final Discussion discussion;
  final VoidCallback onTap;
  final VoidCallback? onAuthorTap;

  /// 点板块胶囊：不传时与点卡片一致（进帖子）。
  final void Function(Tag tag)? onTagTap;

  /// 是否显示所属板块。
  final bool showTags;

  /// 板块名放在标题上方还是作者名后方。
  final CardTagPosition tagPosition;

  /// 是否显示首帖摘要（关掉后只留标题、作者和数据）。
  final bool showSummary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final summary = discussion.summary;
    final allTags = discussion.tags;
    var tags = allTags.where((t) => !t.isChild).toList();
    if (tags.isEmpty) {
      tags = allTags;
    }
    // 板块标识优先取非 AI 板块；AI 生成单独用机器人图标跟在名字后面。
    Tag? boardTag;
    Tag? aiTag;
    for (final t in tags) {
      if (t.isAiTag) {
        aiTag ??= t;
      } else {
        boardTag ??= t;
      }
    }

    return InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_statusBadges().isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: _statusBadges(),
                  ),
                  const SizedBox(height: 10),
                ],
                if (showTags &&
                    tagPosition == CardTagPosition.aboveTitle &&
                    boardTag != null) ...[
                  TagChip(
                    tag: boardTag,
                    compact: true,
                    onTap: onTagTap == null ? null : () => onTagTap!(boardTag!),
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  discussion.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: AppTokens.serifFont,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    letterSpacing: -0.2,
                    color: scheme.onSurface,
                  ),
                ),
                if (showSummary && summary.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Text(
                    summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: scheme.onSurfaceVariant.withOpacity(0.88),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (discussion.author != null) ...[
                      InkWell(
                        onTap: onAuthorTap,
                        borderRadius:
                            BorderRadius.circular(AppTokens.radiusPill),
                        child: UserAvatar(user: discussion.author!, radius: 12),
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              discussion.author?.displayName ?? '未知用户',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          // 板块标识紧跟在用户名后面（首页用缩写名）。
                          if (showTags &&
                              tagPosition == CardTagPosition.afterAuthor &&
                              boardTag != null) ...[
                            const SizedBox(width: 6),
                            TagChip(
                              tag: boardTag,
                              compact: true,
                              label: shortBoardName(boardTag.name),
                              onTap: onTagTap == null
                                  ? null
                                  : () => onTagTap!(boardTag!),
                            ),
                          ],
                          // AI 生成：机器人图标。
                          if (showTags && aiTag != null) ...[
                            const SizedBox(width: 4),
                            TagChip(
                              tag: aiTag,
                              compact: true,
                              onTap: onTagTap == null
                                  ? null
                                  : () => onTagTap!(aiTag!),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Text(
                      timeAgo(discussion.lastPostedAt ?? discussion.createdAt),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant.withOpacity(0.7),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _Metric(
                      icon: Icons.chat_bubble_outlined,
                      value: discussion.commentCount,
                    ),
                    const SizedBox(width: 6),
                    _Metric(
                      icon: Icons.visibility_outlined,
                      value: discussion.views,
                    ),
                  ],
                ),
              ],
            ),
          ),
          // 置顶：左上角一枚图钉，取代原来的「置顶 / 板块置顶」文字胶囊。
          if (_isPinned)
            Positioned(
              left: 3,
              top: 3,
              child: Tooltip(
                message: _pinLabel,
                child: Semantics(
                  label: _pinLabel,
                  child: Transform.rotate(
                    angle: -0.7854, // 45°，针尖朝向卡片角落
                    child: Icon(Icons.push_pin, size: 13, color: _pinColor),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  bool get _isPinned =>
      discussion.isStickiest || discussion.isSticky || discussion.isTagSticky;

  String get _pinLabel {
    if (discussion.isStickiest) return '全站置顶';
    if (discussion.isSticky) return '置顶';
    return '板块置顶';
  }

  /// 全站 / 普通置顶用热红，板块置顶用橙，颜色即层级。
  Color get _pinColor =>
      (discussion.isStickiest || discussion.isSticky)
          ? AppTokens.sticky
          : AppTokens.tagSticky;

  List<Widget> _statusBadges() {
    final badges = <Widget>[];
    if (discussion.hasBestAnswer) {
      badges.add(const _StatusBadge(text: '✓ 已解决', color: AppTokens.solved));
    }
    if (discussion.isLocked) {
      badges.add(const _StatusBadge(text: '已锁定', color: AppTokens.locked));
    }
    return badges;
  }
}

/// 语义色状态胶囊：淡色底 + 同色文字，一眼可辨。
class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: AppTokens.soft(color, 0.13),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
        border: Border.all(color: AppTokens.soft(color, 0.35), width: 0.8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// 互动数据 chip。
class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.value});

  final IconData icon;
  final int value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceVariant.withOpacity(0.5),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 13, color: scheme.onSurfaceVariant.withOpacity(0.75)),
          const SizedBox(width: 4),
          Text(
            value > 999 ? '${(value / 1000).toStringAsFixed(1)}k' : '$value',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant.withOpacity(0.9),
            ),
          ),
        ],
      ),
    );
  }
}
