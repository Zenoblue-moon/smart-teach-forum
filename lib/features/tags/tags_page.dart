import 'package:flutter/material.dart';

import '../../core/design_tokens.dart';
import '../../core/models.dart';
import '../../core/services/forum_service.dart';
import '../../core/tag_icons.dart';
import 'tag_discussions_page.dart';

/// 板块浏览（方案 E · 杂志色块包裹）：
/// 每个主板是一整块取自官网配色的渐变 section，子版以白卡内嵌其中，
/// 用「封闭色块」本身表达「主板 → 子版」的归属关系。
class TagsPage extends StatefulWidget {
  const TagsPage({Key? key}) : super(key: key);

  @override
  State<TagsPage> createState() => _TagsPageState();
}

class _TagsPageState extends State<TagsPage> {
  late Future<List<Tag>> _future;

  @override
  void initState() {
    super.initState();
    _future = ForumService.instance.getTags();
  }

  void _reload() {
    setState(() => _future = ForumService.instance.getTags());
  }

  void _openTag(Tag tag) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => TagDiscussionsPage(tag: tag)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('板块')),
      body: FutureBuilder<List<Tag>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: scheme.primary.withOpacity(0.08),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.cloud_off, size: 34, color: scheme.primary),
                  ),
                  const SizedBox(height: 16),
                  Text('板块加载失败',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface)),
                  const SizedBox(height: 18),
                  ElevatedButton.icon(
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('重试'),
                  ),
                ],
              ),
            );
          }

          final grouped = ForumService.groupTags(snapshot.data!);
          final parents = grouped.keys.toList();

          if (parents.isEmpty) {
            return const Center(child: Text('暂无板块'));
          }

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
              itemCount: parents.length,
              itemBuilder: (context, i) {
                final parent = parents[i];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 13),
                  child: _TagGroup(
                    parent: parent,
                    children: grouped[parent]!,
                    onTapTag: _openTag,
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

/// 官网色为空时的中性回退（墨绿灰，与品牌色同色系）。
const Color _fallbackBoardColor = Color(0xFF4B5B52);

/// 取主板色相，并把明度收敛到「白字对比度 ≥ 4.5:1」（WCAG AA）。
///
/// 智教联盟官网部分主板色过浅（如 #00ffbf、#49e9e6）直接配白字会看不清，
/// 近黑（如 #0b4c18、#000000）则糊成一片。这里保留原始色相，按真实的
/// gamma 相对亮度逐步压暗/提亮，直到白字对比度达标；色相仍与官网一致。
Color boardColor(Tag tag) {
  final parsed = Tag.parseColor(tag.color);
  final raw = parsed != null ? Color(parsed) : _fallbackBoardColor;

  // sRGB 通道线性化 + WCAG 相对亮度。
  double relativeLuminance(Color c) {
    double lin(int v) {
      final s = v / 255;
      return s <= 0.03928 ? s / 12.92 : ((s + 0.055) / 1.055) * ((s + 0.055) / 1.055) * ((s + 0.055) / 1.055);
    }

    return 0.2126 * lin(c.red) + 0.7152 * lin(c.green) + 0.0722 * lin(c.blue);
  }

  // 白字对比度 = 1.05 / (L + 0.05)，要求 ≥ 4.5 → L ≤ 0.1833。
  const maxLuma = 0.183;
  var out = raw;
  for (var i = 0; i < 24 && relativeLuminance(out) > maxLuma; i++) {
    out = Color.lerp(out, Colors.black, 0.05)!;
  }
  // 过暗的字底色可略提亮，避免纯黑糊成一片（对比度上限无需担心）。
  for (var i = 0; i < 6 && relativeLuminance(out) < 0.025; i++) {
    out = Color.lerp(out, Colors.white, 0.04)!;
  }
  return out;
}

class _TagGroup extends StatelessWidget {
  const _TagGroup({
    required this.parent,
    required this.children,
    required this.onTapTag,
  });

  final Tag parent;
  final List<Tag> children;
  final void Function(Tag) onTapTag;

  @override
  Widget build(BuildContext context) {
    // 主板渐变：保留官网色相，末端再压暗一档制造体积感。
    final base = boardColor(parent);
    final deep = Color.lerp(base, Colors.black, 0.18)!;
    final total = children.fold<int>(0, (sum, c) => sum + c.discussionCount);
    final count = children.length;

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [base, deep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        boxShadow: [
          BoxShadow(
            color: base.withOpacity(0.22),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(14, 13, 14, count > 0 ? 13 : 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 主板头部：语义图标 + 名称 + 数量聚合 + 进入箭头，整体可点。
            InkWell(
              onTap: () => onTapTag(parent),
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(
                      TagIcons.of(parent),
                      size: 21,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          parent.name.isEmpty ? '全部板块' : parent.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: AppTokens.serifFont,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          count > 0
                              ? '$count 个子版 · ${total > 0 ? "$total 帖" : "浏览全部"}'
                              : '${parent.discussionCount} 篇主题',
                          style: TextStyle(
                            fontSize: 10.5,
                            color: Colors.white.withOpacity(0.82),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18, color: Colors.white),
                ],
              ),
            ),
            // 子版白卡内嵌在主板色块内部，形成「包裹」归属。
            if (count > 0) ...[
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.55,
                children: [
                  for (final c in children)
                    _ChildTile(
                      tag: c,
                      accent: base,
                      onTap: () => onTapTag(c),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 内嵌子版白卡：真实项目 logo + 名称 + 帖子数。
class _ChildTile extends StatelessWidget {
  const _ChildTile({
    required this.tag,
    required this.accent,
    required this.onTap,
  });

  final Tag tag;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 子版卡不做纯白：用主板色的浅色调（约 32% 混白）继承分组色，
    // 配同色系细边框，既融入主板色块又能保证深色文字清晰。
    final cardTint = Color.lerp(Colors.white, accent, 0.32)!;
    final cardBorder = accent.withOpacity(0.34);
    return Material(
      color: cardTint,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: cardBorder),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: Color.lerp(Colors.white, accent, 0.52),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: _ChildIcon(tag: tag, accent: accent),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tag.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF26332B),
                      ),
                    ),
                    if (tag.discussionCount > 0)
                      Text(
                        '${tag.discussionCount} 帖',
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: Color(0xFF586A5E),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 子版卡图标：优先真实项目 logo，无资源时回退 Material 语义图标。
class _ChildIcon extends StatelessWidget {
  const _ChildIcon({required this.tag, required this.accent});

  final Tag tag;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final logo = TagIcons.logoOf(tag);
    if (logo != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.asset(
          logo,
          width: 26,
          height: 26,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Icon(
            TagIcons.of(tag),
            size: 15,
            color: accent,
          ),
        ),
      );
    }
    return Icon(TagIcons.of(tag), size: 15, color: accent);
  }
}
