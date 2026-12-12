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
    // 板块分两级：主版（如「综合辅助工具」）与子版（如「莫宁岛」）。
    // 以前只取非子版，挂子版的帖子在首页就只剩主版、子版名整个丢了；
    // 现在两级都留，按「主版 › 子版」顺序展示。
    Tag? boardTag;
    Tag? childTag;
    Tag? aiTag;
    for (final t in discussion.tags) {
      if (t.isAiTag) {
        aiTag ??= t;
      } else if (t.isChild) {
        childTag ??= t;
      } else {
        boardTag ??= t;
      }
    }

    return InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          Padding(
            // 底部留 18：右下角那行时间戳（10px）落在底边距里，不占底栏
            // 宽度；比原来只高 4px，视觉高度基本不变。
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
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
                    (boardTag != null || childTag != null)) ...[
                  _BoardPath(
                    parent: boardTag,
                    child: childTag,
                    onTap: onTagTap,
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  discussion.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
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
                // 一条不折行的底栏：头像 · 名字 ……… 板块 · 评论 · 浏览
                //
                // 名字占满左侧剩余宽度：放得下就完整显示，放不下才省略；
                // 板块和数据一起靠右，跟浏览量共用同一条右边线收尾。
                // 时间不在这条线上，它挪到了卡片右下角（Stack 里的 Positioned）。
                LayoutBuilder(
                  builder: (context, constraints) {
                    // 这一行除了名字和板块，还有头像、两枚数据块及它们之间的
                    // 间距。先把这些固定占用扣掉，剩下的都留给板块——板块用
                    // 官方全名（「问题求助专区」不再缩成「问题求助」），名字
                    // 再分剩下的；只有超长板块名才会内部省略。
                    final leading = discussion.author != null ? 32.0 : 0.0;
                    final metrics = 130.0 +
                        (showTags && aiTag != null ? 34.0 : 0.0);
                    const minNameWidth = 72.0;
                    final chipMax = (constraints.maxWidth -
                            leading -
                            metrics -
                            minNameWidth)
                        .clamp(60.0, constraints.maxWidth);
                    final boardOrChild = boardTag ?? childTag;

                    return Row(
                      children: [
                        if (discussion.author != null) ...[
                          InkWell(
                            onTap: onAuthorTap,
                            borderRadius:
                                BorderRadius.circular(AppTokens.radiusPill),
                            child: UserAvatar(
                              user: discussion.author!,
                              radius: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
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
                        // 板块靠右：这一行宽度有限，只放一枚，默认主版
                        // （没有主版时才退到子版）；完整两级留给「标题上方」。
                        if (showTags &&
                            tagPosition == CardTagPosition.afterAuthor &&
                            boardOrChild != null) ...[
                          const SizedBox(width: 6),
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: chipMax),
                            child: TagChip(
                              tag: boardOrChild,
                              compact: true,
                              onTap: () {
                                if (onTagTap != null) onTagTap!(boardOrChild);
                              },
                            ),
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
                        const SizedBox(width: 6),
                        // 回复数、浏览量固定收在行末。
                        _Metric(
                          icon: Icons.chat_bubble_outlined,
                          value: discussion.commentCount,
                        ),
                        const SizedBox(width: 4),
                        _Metric(
                          icon: Icons.visibility_outlined,
                          value: discussion.views,
                        ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          // 时间戳：落在右下角的底边距里，不跟底栏抢宽度。
          Positioned(
            right: 16,
            bottom: 4,
            child: Text(
              timeAgo(discussion.lastPostedAt ?? discussion.createdAt),
              key: const ValueKey('card-time'),
              style: TextStyle(
                fontSize: 10,
                height: 1,
                color: scheme.onSurfaceVariant.withOpacity(0.62),
              ),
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
  Color get _pinColor => (discussion.isStickiest || discussion.isSticky)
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

/// 「主版 › 子版」两级板块胶囊。
///
/// 帖子常挂在子版上（如「综合辅助工具 › 莫宁岛」）。只画主版会把子版名
/// 整个丢掉，所以两级按顺序并排；只有一级时就只留一枚胶囊。用官方全名。
class _BoardPath extends StatelessWidget {
  const _BoardPath({
    Key? key,
    required this.parent,
    required this.child,
    this.onTap,
  }) : super(key: key);

  final Tag? parent;
  final Tag? child;
  final void Function(Tag tag)? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = parent ?? child;
    if (first == null) return const SizedBox.shrink();
    // 只挂子版时 first 就是子版，别把它再画第二遍。
    final second = (child != null && child!.id != first.id) ? child : null;

    return Wrap(
      spacing: 4,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _chip(first),
        if (second != null) ...[
          Text(
            '›',
            style: TextStyle(
              fontSize: 12,
              height: 1.1,
              color: scheme.onSurfaceVariant.withOpacity(0.45),
            ),
          ),
          _chip(second),
        ],
      ],
    );
  }

  Widget _chip(Tag tag) => TagChip(
        tag: tag,
        compact: true,
        onTap: onTap == null ? null : () => onTap!(tag),
      );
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
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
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
