import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/image_saver.dart';
import '../core/utils.dart';

/// 帖子正文 HTML 渲染。
///
/// 特殊处理：
/// - 楼层引用（PostMention）渲染为「回复图标 + 昵称」，点击跳转到对应楼层；
/// - 普通链接、图片等按默认行为处理。
class HtmlContent extends StatelessWidget {
  const HtmlContent({
    Key? key,
    required this.html,
    this.onImageTap,
    this.onFloorLink,
    this.onUserLink,
  }) : super(key: key);

  final String html;
  final void Function(List<String> urls, int index)? onImageTap;
  final void Function(String discussionId, int postNumber)? onFloorLink;
  final void Function(String username)? onUserLink;

  static final RegExp _floorRe = RegExp(r'/d/(\d+)(?:/(\d+))?');
  static final RegExp _userRe = RegExp(r'/u/([^/?#]+)');

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GestureDetector(
      // 长按正文弹出可选中文本面板（Flutter 3.0 无 SelectionArea，
      // 直接给 Html 加选择会牺牲图片/表格渲染，故采用面板方式）。
      onLongPress: () => _showTextSelection(context),
      child: Html(
      data: resolveHtmlAssets(html),
      onLinkTap: (url, ctx, attributes, element) {
        _handleLink(url);
      },
      customRender: {
        // 楼层引用：回复图标 + 昵称，点击跳转到对应楼层。
        'a': (RenderContext context, Widget parsedChild) {
          final tree = context.tree;
          if (!tree.elementClasses.contains('PostMention')) return null;

          final href = tree.attributes['href'] ?? '';
          final name = (tree.element?.text ?? '').trim();

          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _PostMentionInline(
              name: name.isNotEmpty ? name : '原回复',
              color: scheme.primary,
              onTap: () {
                final m = _floorRe.firstMatch(href);
                if (m == null) return;
                final dId = m.group(1) ?? '';
                final num = int.tryParse(m.group(2) ?? '') ?? 0;
                if (dId.isNotEmpty) onFloorLink?.call(dId, num);
              },
            ),
          );
        },
        // 图片：整行渲染（多图纵向排列，不再被挤到屏幕外），
        // 点击只打开应用内预览，绝不跳转浏览器。
        'img': (RenderContext context, Widget parsedChild) {
          final attrs = context.tree.attributes;
          // FoF Upload + FancyBox 会输出懒加载图片：真实地址在
          // data-lazy-src / data-src 里，src 为空。这里按优先级回退，
          // 否则图片会被渲染成空白。
          var src = attrs['src'] ?? '';
          if (src.isEmpty) src = attrs['data-lazy-src'] ?? '';
          if (src.isEmpty) src = attrs['data-src'] ?? '';
          final url = resolveAssetUrl(src);
          if (url.isEmpty) return null;

          final lower = url.toLowerCase();
          // 数据 URI / SVG / asset 交给 flutter_html 默认渲染，避免误处理。
          if (lower.startsWith('data:') ||
              lower.endsWith('.svg') ||
              url.startsWith('asset:')) {
            return null;
          }

          final urls = extractImageUrls(html);
          var idx = urls.indexOf(url);
          if (idx < 0) idx = 0;
          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _HtmlImage(
              url: url,
              onTap: () => onImageTap?.call(urls, idx),
            ),
          );
        },
      },
      style: {
        'body': Style(
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          fontSize: const FontSize(15),
          lineHeight: const LineHeight(1.6),
          color: scheme.onSurface,
        ),
        'p': Style(margin: const EdgeInsets.symmetric(vertical: 4)),
        'a': Style(color: scheme.primary, textDecoration: TextDecoration.none),
        'blockquote': Style(
          backgroundColor: scheme.primary.withOpacity(0.06),
          border: Border(
            left: BorderSide(color: scheme.primary.withOpacity(0.5), width: 3),
          ),
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        'code': Style(
          backgroundColor: scheme.onSurface.withOpacity(0.08),
          fontFamily: 'monospace',
        ),
        'pre': Style(
          backgroundColor: scheme.onSurface.withOpacity(0.08),
          padding: const EdgeInsets.all(10),
          margin: const EdgeInsets.symmetric(vertical: 8),
        ),
        'img': Style(margin: const EdgeInsets.symmetric(vertical: 6)),
        'table': Style(
          border: Border.all(color: scheme.outline),
          margin: const EdgeInsets.symmetric(vertical: 8),
        ),
        'td': Style(
          border: Border.all(color: scheme.outline),
          padding: const EdgeInsets.all(6),
        ),
        'th': Style(
          border: Border.all(color: scheme.outline),
          padding: const EdgeInsets.all(6),
          backgroundColor: scheme.primary.withOpacity(0.08),
          fontWeight: FontWeight.bold,
        ),
        'ul': Style(margin: const EdgeInsets.only(left: 18, top: 4, bottom: 8)),
        'ol': Style(margin: const EdgeInsets.only(left: 18, top: 4, bottom: 8)),
        'h1': Style(fontSize: const FontSize(22), fontWeight: FontWeight.bold),
        'h2': Style(fontSize: const FontSize(20), fontWeight: FontWeight.bold),
        'h3': Style(fontSize: const FontSize(18), fontWeight: FontWeight.bold),
      },
      ),
    );
  }

  /// 长按正文弹出「选择文字」面板，把纯文本放进 SelectableText 供选中复制。
  void _showTextSelection(BuildContext context) {
    final plain = stripHtml(html);
    if (plain.trim().isEmpty) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text('选择文字',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: plain));
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('已复制全部文字'),
                            duration: Duration(seconds: 1),
                          ),
                        );
                      },
                      icon: const Icon(Icons.copy_all, size: 18),
                      label: const Text('复制全部'),
                    ),
                  ],
                ),
                const Divider(height: 1),
                const SizedBox(height: 8),
                Flexible(
                  child: SingleChildScrollView(
                    child: SelectableText(
                      plain,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.6,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _handleLink(String? url) async {
    if (url == null || url.isEmpty) return;

    // 楼层引用跳转
    final floor = _floorRe.firstMatch(url);
    if (floor != null) {
      final dId = floor.group(1) ?? '';
      final num = int.tryParse(floor.group(2) ?? '') ?? 0;
      if (dId.isNotEmpty) {
        onFloorLink?.call(dId, num);
        return;
      }
    }

    // 用户主页跳转
    final user = _userRe.firstMatch(url);
    if (user != null) {
      final uname = user.group(1) ?? '';
      if (uname.isNotEmpty) {
        onUserLink?.call(uname);
        return;
      }
    }

    // 外部链接
    final uri = Uri.tryParse(url);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (_) {}
    }
  }
}

/// 帖子内的图片：占满整行显示，点击触发回调（应用内预览）。
class _HtmlImage extends StatelessWidget {
  const _HtmlImage({Key? key, required this.url, required this.onTap})
      : super(key: key);

  final String url;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: GestureDetector(
        onTap: onTap,
        onLongPress: () => _saveImage(context),
        behavior: HitTestBehavior.opaque,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w =
                  constraints.maxWidth.isFinite && constraints.maxWidth > 0
                      ? constraints.maxWidth
                      : MediaQuery.of(context).size.width;
              return CachedNetworkImage(
                imageUrl: url,
                width: w,
                fit: BoxFit.fitWidth,
                placeholder: (_, __) => Container(
                  height: 160,
                  color: scheme.onSurface.withOpacity(0.06),
                  alignment: Alignment.center,
                  child: const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
                errorWidget: (_, __, ___) => Container(
                  height: 120,
                  color: scheme.onSurface.withOpacity(0.06),
                  alignment: Alignment.center,
                  child: Icon(Icons.broken_image_outlined,
                      color: scheme.onSurfaceVariant),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// 长按图片保存到相册。
  Future<void> _saveImage(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('正在保存图片…'),
        duration: Duration(seconds: 1),
      ),
    );
    final ok = await ImageSaver.saveFromUrl(url);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(content: Text(ok ? '已保存到相册' : '保存失败，请检查存储权限')),
    );
  }
}

/// 楼层引用的内联样式：回复图标 + 昵称。
class _PostMentionInline extends StatelessWidget {
  const _PostMentionInline({
    Key? key,
    required this.name,
    required this.color,
    required this.onTap,
  }) : super(key: key);

  final String name;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.reply, size: 16, color: color),
          const SizedBox(width: 4),
          Text(
            name,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w500,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}
