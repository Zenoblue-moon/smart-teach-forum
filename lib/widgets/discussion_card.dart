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
            // 上下留白比早先更宽松：首页卡片此前偏扁，标题、摘要、底栏
            // 挤在一起。时间已经并进作者块，底部不用再单独留位置。
            padding: const EdgeInsets.fromLTRB(16, 17, 16, 17),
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
                // 一条不折行的底栏：头像 +（名字 / 时间）……… 板块 · 评论 · 浏览
                //
                // 作者块改成上下两行：名字在上、时间紧贴其下，头像居左、
                // 与这两行整体垂直居中（和论坛原版的信息层级一致）。
                // 板块和数据继续收在行末，跟浏览量共用同一条右边线。
                LayoutBuilder(
                  builder: (context, constraints) {
                    // 这一行要分给：头像、名字块、板块胶囊、AI 图标、两枚数据块
                    // 以及它们之间的间距。以前这些是按 130 / 34 拍脑袋估的，
                    // 带 AI 标的帖子在 360 宽屏上只剩 60px 给板块，「综合辅助
                    // 工具」被截成「综合辅…」。现在按实际字号量一遍：数字宽度、
                    // 图标宽度都算准，剩下的全给板块，只有名字真的放不下
                    // （< 48px）才让板块让位。
                    final scale = MediaQuery.textScaleFactorOf(context);
                    // 测量用的字体必须和真正渲染的一致（测试环境默认 Ahem，
                    // 不显式带上 family 会量出完全不同的宽度）。
                    final family =
                        DefaultTextStyle.of(context).style.fontFamily;
                    final hasTag = showTags &&
                        tagPosition == CardTagPosition.afterAuthor &&
                        (boardTag ?? childTag) != null;
                    final hasAi = showTags && aiTag != null;

                    const avatarSize = 36.0;
                    const avatarGap = 10.0;
                    final leading =
                        discussion.author != null ? avatarSize + avatarGap : 0.0;
                    final metricsW =
                        _metricWidth(discussion.commentCount, scale, family) +
                            4 +
                            _metricWidth(discussion.views, scale, family);
                    final fixed = leading +
                        (hasTag ? 6.0 : 0.0) +
                        (hasAi ? 4.0 + _aiChipWidth : 0.0) +
                        6.0 +
                        metricsW;

                    const minNameWidth = 48.0;
                    // 板块最多占这一行的 60%：名字再长也要留出能认出人的
                    // 开头；超长英文板名（InkCanvasForClass …）在这里兜底。
                    final tagCap = constraints.maxWidth * 0.6;
                    final raw = constraints.maxWidth - fixed - minNameWidth;
                    final chipMax = raw.clamp(36.0, tagCap);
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
                              radius: avatarSize / 2,
                              // 首页卡片不画身份角标：这里已经有板块/AI 标
                              // 签，再叠一个会把 36px 的头像挤得很花。
                              showGroupBadge: false,
                            ),
                          ),
                          const SizedBox(width: avatarGap),
                        ],
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                discussion.author?.displayName ?? '未知用户',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                timeAgo(discussion.lastPostedAt ??
                                    discussion.createdAt),
                                key: const ValueKey('card-time'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.2,
                                  color: scheme.onSurfaceVariant
                                      .withOpacity(0.7),
                                ),
                              ),
                            ],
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
        color: AppTokens.soft(color, 0.16),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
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
            _metricText(value),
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


/// 数据 chip 里那串数字（4 位以上缩成 1.2k）。
String _metricText(int value) =>
    value > 999 ? '${(value / 1000).toStringAsFixed(1)}k' : '$value';

/// 按实际字号量一段文字的单行宽度，用于底栏的宽度分配。
double _measureText(
  String text,
  TextStyle style,
  double textScaleFactor,
  String? fontFamily,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: fontFamily == null ? style : style.copyWith(fontFamily: fontFamily),
    ),
    maxLines: 1,
    textDirection: TextDirection.ltr,
    textScaleFactor: textScaleFactor,
  )..layout();
  return painter.width;
}

/// 一枚数据 chip 的宽度：左右各 6 内边距 + 13 图标 + 4 间隙 + 数字。
double _metricWidth(int value, double textScaleFactor, String? fontFamily) {
  return 12.0 +
      13.0 +
      4.0 +
      _measureText(
        _metricText(value),
        const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
        textScaleFactor,
        fontFamily,
      );
}

/// AI 胶囊只画一个图标：6 + 6 内边距 + 12 图标 + 0.8 描边（两侧）。
const double _aiChipWidth = 25.6;
