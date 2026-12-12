import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
// flutter_html 也导出了同名导航类型，这里隐藏掉，统一用 WebView 的版本。
import 'package:flutter_html/flutter_html.dart'
    hide NavigationDecision, NavigationDelegate, NavigationRequest;
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/image_saver.dart';
import '../core/services/github_repo_service.dart';
import '../core/services/link_preview_service.dart';
import '../core/services/webview_tuning.dart';
import '../core/design_tokens.dart';
import '../core/tag_icons.dart';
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
    this.onTagTap,
  }) : super(key: key);

  final String html;
  final void Function(List<String> urls, int index)? onImageTap;
  final void Function(String discussionId, int postNumber)? onFloorLink;
  final void Function(String username)? onUserLink;

  /// 点正文里的板块胶囊：slug、显示名、官网色（可能为空）。
  final void Function(String slug, String name, String color)? onTagTap;

  static final RegExp _floorRe = RegExp(r'/d/(\d+)(?:/(\d+))?');
  static final RegExp _userRe = RegExp(r'/u/([^/?#]+)');
  static final RegExp _tagRe = RegExp(r'/t/([^/?#]+)');

  @override
  Widget build(BuildContext context) {
    // 图片地址只解析一次：原先每个 img 的 customRender 都全量正则扫描
    // 整篇正文（多图帖子为 O(n²)），这里提取一次供所有图片复用。
    final imageUrls = extractImageUrls(html);
    final blocks = splitHtmlBlocks(resolveHtmlAssets(html));

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite && constraints.maxWidth > 0
            ? constraints.maxWidth
            : MediaQuery.of(context).size.width - 32;

        final children = <Widget>[];
        for (var i = 0; i < blocks.length; i++) {
          final block = blocks[i];
          if (block.isEmbed) {
            final info = block.embed!;
            children.add(_InlineEmbedPlayer(
              key: ValueKey('embed:$i:${info.src}'),
              src: info.src,
              landingUrl: info.landing,
              platform: info.platform,
              width: width,
              height: info.fixedHeight > 0 ? info.fixedHeight : width * 9 / 16,
            ));
          } else if (block.isCloud) {
            final info = block.cloud!;
            children.add(_CloudCard(
              key: ValueKey('cloud:$i:${info.url}'),
              url: info.url,
              title: info.title,
              password: info.password,
              type: info.type,
              width: width,
            ));
          } else if (block.isImage) {
            final info = block.image!;
            var idx = imageUrls.indexOf(info.url);
            if (idx < 0) idx = 0;
            children.add(_HtmlImage(
              key: ValueKey('img:$i:${info.url}'),
              url: info.url,
              onTap: () => onImageTap?.call(imageUrls, idx),
            ));
          } else if (block.isImageGroup) {
            final list = block.images!;
            children.add(_ImageCarousel(
              key: ValueKey('imgs:$i:${list.first.url}'),
              images: list,
              width: width,
              onTap: (index) {
                final all = imageUrls.isEmpty
                    ? list.map((e) => e.url).toList()
                    : imageUrls;
                final url = list[index].url;
                var idx = all.indexOf(url);
                if (idx < 0) idx = 0;
                onImageTap?.call(all, idx);
              },
            ));
          } else if (block.isGithub) {
            children.add(_GithubRepoCard(
              key: ValueKey('gh:$i:${block.github!.fullName}'),
              info: block.github!,
              width: width,
            ));
          } else if (block.isLink) {
            children.add(_LinkPreviewCard(
              key: ValueKey('link:$i:${block.link!.url}'),
              url: block.link!.url,
              width: width,
            ));
          } else if (block.html.trim().isNotEmpty) {
            children.add(_buildHtml(context, block.html, imageUrls));
          }
        }

        return GestureDetector(
          // 长按正文弹出可选中文本面板（Flutter 3.0 无 SelectionArea，
          // 直接给 Html 加选择会牺牲图片/表格渲染，故采用面板方式）。
          onLongPress: () => _showTextSelection(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        );
      },
    );
  }

  /// 渲染一段普通 HTML。
  ///
  /// 注意这里只处理**行内**自定义节点：flutter_html 2.x 会把 customRender
  /// 的返回值一律包成 WidgetSpan，所以播放器 / 网盘卡这类需要原生控件或
  /// 整块布局的节点已经在 [splitHtmlBlocks] 阶段切出去了。
  Widget _buildHtml(
      BuildContext context, String segment, List<String> imageUrls) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Html(
      data: segment,
      onLinkTap: (url, ctx, attributes, element) {
        _handleLink(context, url, imageUrls);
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

          var idx = imageUrls.indexOf(url);
          if (idx < 0) idx = 0;
          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _HtmlImage(
              url: url,
              onTap: () => onImageTap?.call(imageUrls, idx),
            ),
          );
        },
        // 板块标签（TagMention）：圆形色底图标 + 名称的 App 风格胶囊。
        'span': (RenderContext context, Widget parsedChild) {
          final tree = context.tree;
          if (!tree.elementClasses.contains('st-tagxb')) return null;
          final name = tree.attributes['data-name'] ?? '';
          if (name.isEmpty) return null;
          final colorHex = tree.attributes['data-color'] ?? '';
          final href = tree.attributes['data-url'] ?? '';
          final slug = _tagRe.firstMatch(href)?.group(1) ?? '';
          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _TagMentionChip(
              name: name,
              icon: TagIcons.fromFaClass(tree.attributes['data-icon'] ?? ''),
              color: colorFromHex(colorHex, fallback: scheme.primary),
              onTap: slug.isEmpty || onTagTap == null
                  ? null
                  : () => onTagTap!(slug, name, colorHex),
            ),
          );
        },
        // 警示框：BBCode [AWARNING] / [BWARNING] 等扩展输出的色块。
        'div': (RenderContext context, Widget parsedChild) {
          final theme = _alertTheme(context.tree.elementClasses);
          if (theme == null) return null;
          final text = (context.tree.element?.text ?? '').trim();
          if (text.isEmpty) return null;
          final width = (MediaQuery.of(context.buildContext).size.width - 64)
              .clamp(220.0, 560.0);
          return WidgetSpan(
            alignment: PlaceholderAlignment.middle,
            child: _AlertBox(
              text: text,
              color: theme.color,
              icon: theme.icon,
              width: width,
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
          backgroundColor: scheme.primary.withOpacity(0.09),
          border: Border(
            left: BorderSide(color: scheme.primary, width: 3),
          ),
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        ),
        // 行内 code 用主色文字 + 淡底；深色下主色若偏暗，按底色提亮。
        'code': Style(
          backgroundColor: scheme.onSurface.withOpacity(isDark ? 0.10 : 0.09),
          fontFamily: 'monospace',
          color: isDark
              ? AppTokens.readableOn(scheme.primary, const Color(0xFF232623))
              : scheme.primary,
        ),
        // 代码块：浅色下保持「深底浅字」的终端观感；深色下换成比页面亮
        // 一档的深灰，靠描边和正文区分，不再出现一块刺眼的浅色底。
        'pre': Style(
          backgroundColor: isDark
              ? const Color(0xFF1C1F1C)
              : scheme.onSurface.withOpacity(0.86),
          color: isDark ? const Color(0xFFE6E9E6) : scheme.surface,
          border: isDark
              ? Border.all(color: Colors.white.withOpacity(0.10), width: 0.8)
              : null,
          padding: const EdgeInsets.all(12),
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

  void _handleLink(
      BuildContext context, String? url, List<String> imageUrls) async {
    if (url == null || url.isEmpty) return;

    // 图片直链（如 FancyBox 的 <a href="….jpg"> 包着 <img>）：
    // 走应用内预览，绝不能跳浏览器。
    final lower = url.toLowerCase();
    final isImage =
        RegExp(r'\.(png|jpe?g|gif|webp|bmp|avif)(\?|#|$)').hasMatch(lower) ||
            lower.contains('/assets/files/') && imageUrls.contains(url);
    if (isImage) {
      var idx = imageUrls.indexOf(url);
      if (idx < 0) idx = 0;
      onImageTap?.call(imageUrls.isEmpty ? [url] : imageUrls, idx);
      return;
    }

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

    // 外部链接：先在应用内打开（顶部可切到系统浏览器）。直接甩到浏览器
    // 会把用户从帖子里踢出去，读完还得自己找回来。
    final uri = Uri.tryParse(url);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      final host =
          uri.host.startsWith('www.') ? uri.host.substring(4) : uri.host;
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _LinkBrowserPage(
            url: url,
            title: host.isEmpty ? '外部链接' : host,
          ),
        ),
      );
    }
  }
}

/// 帖子内的图片：占满整行显示，点击触发回调（应用内预览）。
/// 连续多图的横向滑动组。
///
/// 正文里「一段一张图、连贴六七张」时，竖排会把帖子拉成一条很长的画廊。
/// 这里改成一行横向滑动：固定高度、按原始比例缩放，右下角标页码；
/// 点一下进大图浏览，长按保存当前这张。
class _ImageCarousel extends StatefulWidget {
  const _ImageCarousel({
    Key? key,
    required this.images,
    required this.width,
    required this.onTap,
  }) : super(key: key);

  final List<PostImage> images;
  final double width;
  final void Function(int index) onTap;

  @override
  State<_ImageCarousel> createState() => _ImageCarouselState();
}

class _ImageCarouselState extends State<_ImageCarousel> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 高度按正文宽度取 0.62：16:9 的截图基本能铺满，竖图按 contain 留边。
    final height = (widget.width * 0.62).clamp(170.0, 340.0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: SizedBox(
        height: height,
        child: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: widget.images.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final url = widget.images[i].url;
                return GestureDetector(
                  onTap: () => widget.onTap(i),
                  onLongPress: () => _save(context, url),
                  child: Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        color: scheme.onSurface.withOpacity(0.05),
                        child: CachedNetworkImage(
                          imageUrl: url,
                          fit: BoxFit.contain,
                          placeholder: (_, __) => const Center(
                            child: SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          errorWidget: (_, __, ___) => Center(
                            child: Icon(
                              Icons.broken_image_outlined,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            // 页码：比小圆点更省地方，也直接告诉用户一共几张。
            Positioned(
              right: 10,
              bottom: 9,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${_index + 1} / ${widget.images.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save(BuildContext context, String url) async {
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
              // 块级渲染时父宽即正文宽：小图保持原尺寸（不拉伸），
              // 大图按宽度等比缩小。
              return ConstrainedBox(
                constraints: BoxConstraints(maxWidth: w),
                child: CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  placeholder: (_, __) => Container(
                    width: w,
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
                    width: w,
                    height: 120,
                    color: scheme.onSurface.withOpacity(0.06),
                    alignment: Alignment.center,
                    child: Icon(Icons.broken_image_outlined,
                        color: scheme.onSurfaceVariant),
                  ),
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

/// 帖内媒体播放器（B站 / 网易云等）。
///
/// 网页版论坛里这些嵌入就是 `<iframe>`，可以直接播放；Flutter 侧加载同一个
/// 播放页即可还原。但 WebView 很重、正文里可能同屏出现多个，所以默认只画
/// 品牌封面，**点击后才创建 WebView**，避免列表滚动掉帧。
class _InlineEmbedPlayer extends StatefulWidget {
  const _InlineEmbedPlayer({
    Key? key,
    required this.src,
    required this.landingUrl,
    required this.platform,
    required this.width,
    required this.height,
  }) : super(key: key);

  final String src;
  final String landingUrl;
  final String platform;
  final double width;
  final double height;

  @override
  State<_InlineEmbedPlayer> createState() => _InlineEmbedPlayerState();
}

/// 桌面 UA：给没有 viewport meta 的页面（网易云）用，避免移动端按 980 宽缩放。
const String _desktopUserAgent =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36';

class _InlineEmbedPlayerState extends State<_InlineEmbedPlayer> {
  bool get _isBili => widget.platform == 'bilibili';
  bool get _isMusic => widget.platform == 'netease';

  Color get _brand {
    if (_isBili) return const Color(0xFFFB7299);
    if (_isMusic) return const Color(0xFFE60026);
    return Theme.of(context).colorScheme.primary;
  }

  String get _label {
    if (_isBili) return '哔哩哔哩';
    if (_isMusic) return '网易云音乐';
    return '嵌入媒体';
  }

  IconData get _icon {
    if (_isBili) return Icons.play_circle_fill_rounded;
    if (_isMusic) return Icons.music_note_rounded;
    return Icons.ondemand_video_rounded;
  }

  /// 只允许播放器自身域名在 WebView 内跳转，其余（点 B 站 logo 去首页、
  /// 点视频进详情页）交给浏览器，避免用户在播放器里迷路。
  NavigationDecision _onNavigation(NavigationRequest request) {
    final uri = Uri.tryParse(request.url);
    if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
      return NavigationDecision.navigate;
    }
    final srcHost = Uri.tryParse(widget.src)?.host ?? '';
    final host = uri.host;
    final sameHost =
        srcHost.isNotEmpty && (host == srcHost || host.endsWith('.$srcHost'));
    final known = host.endsWith('bilibili.com') ||
        host.endsWith('163.com') ||
        host.endsWith('126.net');
    if (sameHost || known) return NavigationDecision.navigate;
    launchUrl(uri, mode: LaunchMode.externalApplication);
    return NavigationDecision.prevent;
  }

  void _openExternal() {
    final uri = Uri.tryParse(widget.landingUrl);
    if (uri == null) return;
    launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _openFullscreen() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => _EmbedPlayerPage(
          src: widget.src,
          title: _label,
          platform: widget.platform,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: widget.width,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: _brand.withOpacity(0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _brand.withOpacity(0.22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              height: 30,
              padding: const EdgeInsets.only(left: 10, right: 2),
              color: _brand.withOpacity(0.10),
              child: Row(
                children: [
                  Icon(_icon, size: 14, color: _brand),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _brand,
                      ),
                    ),
                  ),
                  // 播放前后都给全屏入口：网易云窗口态只有 96 高，想听歌看词
                  // 时还能放大；设备限制窗口态播放时也有第二条路。
                  _toolButton(Icons.fullscreen_rounded, '全屏', _openFullscreen),
                  _toolButton(
                      Icons.open_in_new_rounded, '浏览器打开', _openExternal),
                ],
              ),
            ),
            SizedBox(
              width: widget.width,
              height: widget.height,
              child: WebView(
                // 先停在空白页，再由 controller 带 Referer 加载：
                // 网易云外链播放器会校验来源，`initialUrl` 无法附加请求头。
                initialUrl: 'about:blank',
                javascriptMode: JavascriptMode.unrestricted,
                // 网易云 outchain 页面没有 viewport meta：移动 UA 下浏览器按
                // 980 CSS 宽排版再整体缩放，播放器会被压成「邮票」，下方还留
                // 一大片空白——看起来就是「框太小」。桌面 UA 才能按正常 CSS
                // 宽度排版，跟网页版 iframe 里的观感一致。
                userAgent: _isMusic ? _desktopUserAgent : null,
                onWebViewCreated: (controller) {
                  if (_isMusic) {
                    controller.loadUrl(
                      widget.src,
                      headers: const {
                        'Referer': 'https://music.163.com/',
                      },
                    );
                  } else {
                    controller.loadUrl(widget.src);
                  }
                  WebViewTuning.allowMixedContent();
                },
                // 窗口态也必须允许媒体播放：B站 / 网易云的播放按钮是
                // JS 调 play()，默认策略下 WebView 会判定「非用户手势」
                // 而拒绝播放（全屏页之前能播正是因为设了这个）。
                initialMediaPlaybackPolicy:
                    AutoMediaPlaybackPolicy.always_allow,
                allowsInlineMediaPlayback: true,
                // 2.0.x 的 navigationDelegate 直接就是回调函数签名。
                navigationDelegate: _onNavigation,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolButton(IconData icon, String tooltip, VoidCallback onTap) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Icon(icon, size: 15, color: _brand.withOpacity(0.9)),
        ),
      ),
    );
  }
}

/// 播放器全屏页（视频按 16:9 居中；网易云是加宽的播放条）。
class _EmbedPlayerPage extends StatelessWidget {
  const _EmbedPlayerPage({
    Key? key,
    required this.src,
    required this.title,
    this.platform = 'embed',
  }) : super(key: key);

  final String src;
  final String title;
  final String platform;

  bool get _isMusic => platform == 'netease';

  @override
  Widget build(BuildContext context) {
    final player = WebView(
      // 网易云要带 Referer，`initialUrl` 加不了请求头，只能先开空白页。
      initialUrl: _isMusic ? 'about:blank' : src,
      javascriptMode: JavascriptMode.unrestricted,
      userAgent: _isMusic ? _desktopUserAgent : null,
      initialMediaPlaybackPolicy: AutoMediaPlaybackPolicy.always_allow,
      onWebViewCreated: (controller) {
        if (_isMusic) {
          controller.loadUrl(
            src,
            headers: const {'Referer': 'https://music.163.com/'},
          );
        }
        WebViewTuning.allowMixedContent();
      },
    );

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(title, style: const TextStyle(fontSize: 15)),
      ),
      body: _isMusic
          // 播放条本体只有 90 高，铺满屏也还是那条，给它一块白底居中显示。
          ? Align(
              alignment: Alignment.topCenter,
              child: Container(
                height: 120,
                color: Colors.white,
                child: player,
              ),
            )
          : Center(
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: player,
              ),
            ),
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

/// 正文里的板块标签（`[#板块]` / TagMention）。
///
/// 官网用 CSS 变量 `--color` 上色、FontAwesome `<i>` 做图标，两者 flutter_html
/// 都不认，原样渲染只剩一串灰字链接。这里按官网色重画成「圆形色底图标 +
/// 名称」的胶囊，和 App 内其它板块标识保持同一套语言。
class _TagMentionChip extends StatelessWidget {
  const _TagMentionChip({
    Key? key,
    required this.name,
    required this.icon,
    required this.color,
    this.onTap,
  }) : super(key: key);

  final String name;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // 官网部分主色很浅（#feb4b4）或很近黑（#0b4c18）：浅色主题压暗、
    // 深色主题提亮，统一按「12~18% 主色叠在正文背景上」的实际底色算对比度。
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chipBg = Color.alphaBlend(
      color.withOpacity(isDark ? 0.18 : 0.12),
      Theme.of(context).scaffoldBackgroundColor,
    );
    final textColor = AppTokens.readableOn(color, chipBg);
    final onDot = ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black87;

    final chip = Padding(
      padding: const EdgeInsets.only(right: 5, bottom: 3),
      child: Container(
        padding: const EdgeInsets.fromLTRB(3, 3, 9, 3),
        decoration: BoxDecoration(
          color: color.withOpacity(isDark ? 0.18 : 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withOpacity(isDark ? 0.42 : 0.26)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 18,
              height: 18,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: Icon(icon, size: 10.5, color: onDot),
            ),
            const SizedBox(width: 5),
            Text(
              name,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap == null) return chip;
    // 用 GestureDetector 而非 InkWell：胶囊挂在 WidgetSpan 里，没有 Material
    // 祖先，水波纹画不出来，反而会把点击区域吃掉。
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: chip,
    );
  }
}

/// 警示框配色（BBCode [AWARNING] / [BWARNING] 系列）。
class _AlertStyle {
  const _AlertStyle(this.color, this.icon);

  final Color color;
  final IconData icon;
}

_AlertStyle? _alertTheme(List<String> classes) {
  if (classes.contains('aaerror') || classes.contains('bberror')) {
    return const _AlertStyle(Color(0xFFE5484D), Icons.error_outline);
  }
  if (classes.contains('aasuccess') || classes.contains('bbsuccess')) {
    return const _AlertStyle(Color(0xFF2E9E6B), Icons.check_circle_outline);
  }
  if (classes.contains('aainfo')) {
    return const _AlertStyle(Color(0xFF3B82F6), Icons.info_outline);
  }
  if (classes.contains('bbwarning') || classes.contains('aacustom')) {
    return const _AlertStyle(Color(0xFFD99A00), Icons.warning_amber_rounded);
  }
  if (classes.contains('aaalert')) {
    return const _AlertStyle(Color(0xFF6B7280), Icons.sticky_note_2_outlined);
  }
  return null;
}

/// 正文警示框：左侧色条 + 淡色底，保留网页版的语义色。
class _AlertBox extends StatelessWidget {
  const _AlertBox({
    Key? key,
    required this.text,
    required this.color,
    required this.icon,
    required this.width,
  }) : super(key: key);

  final String text;
  final Color color;
  final IconData icon;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(11, 9, 12, 9),
        decoration: BoxDecoration(
          color: color.withOpacity(0.09),
          borderRadius: BorderRadius.circular(9),
          // 圆角容器只能用四边同宽的边框：左侧单独描边会触发 Flutter 的
          // 「borderRadius 仅支持均匀 Border」断言。
          border: Border.all(color: color.withOpacity(0.30)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 正文外链的预览卡：缩略图 + 标题 + 描述 + 域名。
///
/// 论坛网页版由 datlechin-link-preview 在浏览器里抓取渲染，客户端没有 DOM，
/// 只能自己请求同一个接口再画一张卡。抓不到数据时静默隐藏——正文里原本的
/// 链接文字还在，不会留下空壳。
/// GitHub 仓库卡（`fof/github-embed` 扩展的输出）。
///
/// 正文里的仓库链接原本只剩一行名字和一个渲染不出来的 FontAwesome 图标；
/// 这里统一成与网盘卡 / 预览卡同风格的卡片：图标 + owner/repo + 描述 +
/// star / 语言。仓库名来自链接本身，不依赖网络；描述等字段异步补。
class _GithubRepoCard extends StatefulWidget {
  const _GithubRepoCard({Key? key, required this.info, required this.width})
      : super(key: key);

  final GithubInfo info;
  final double width;

  @override
  State<_GithubRepoCard> createState() => _GithubRepoCardState();
}

class _GithubRepoCardState extends State<_GithubRepoCard> {
  late final Future<GithubRepoInfo?> _future =
      GithubRepoService.fetch(widget.info.owner, widget.info.repo);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: _open,
          onLongPress: () => launchUrl(
            Uri.parse(widget.info.url),
            mode: LaunchMode.externalApplication,
          ),
          child: Container(
            width: widget.width,
            padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
            decoration: BoxDecoration(
              color: scheme.surfaceVariant.withOpacity(0.4),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: scheme.outline.withOpacity(0.28)),
            ),
            child: Row(
              children: [
                _logo(scheme),
                const SizedBox(width: 10),
                Expanded(child: _body(scheme)),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _logo(ColorScheme scheme) {
    return Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.onSurface.withOpacity(0.06),
        borderRadius: BorderRadius.circular(9),
      ),
      // 单色 PNG 用 srcIn 染色，深浅色模式下都能看清。
      child: Image.asset(
        'assets/github_mark.png',
        width: 20,
        height: 20,
        color: scheme.onSurface,
        colorBlendMode: BlendMode.srcIn,
      ),
    );
  }

  Widget _body(ColorScheme scheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.info.fullName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.25,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
        FutureBuilder<GithubRepoInfo?>(
          future: _future,
          builder: (context, snapshot) {
            final data = snapshot.data;
            final desc = data?.description ?? '';
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (desc.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    desc,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 4),
                _meta(scheme, data),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _meta(ColorScheme scheme, GithubRepoInfo? data) {
    final labelStyle = TextStyle(
      fontSize: 10.5,
      fontWeight: FontWeight.w600,
      color: scheme.onSurfaceVariant,
    );
    return Row(
      children: [
        Text('GitHub 仓库', style: labelStyle),
        if (data != null && data.stars > 0) ...[
          const SizedBox(width: 8),
          const Icon(Icons.star_rounded, size: 12, color: Color(0xFFE0A63A)),
          const SizedBox(width: 2),
          Text(_stars(data.stars), style: labelStyle),
        ],
        if (data != null && data.language.isNotEmpty) ...[
          const SizedBox(width: 8),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: scheme.primary,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              data.language,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
        ],
      ],
    );
  }

  String _stars(int value) {
    if (value < 1000) return '$value';
    final k = value / 1000;
    return k >= 10 ? '${k.round()}k' : '${k.toStringAsFixed(1)}k';
  }

  void _open() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _LinkBrowserPage(
          url: widget.info.url,
          title: widget.info.fullName,
        ),
      ),
    );
  }
}

class _LinkPreviewCard extends StatefulWidget {
  const _LinkPreviewCard({
    Key? key,
    required this.url,
    required this.width,
  }) : super(key: key);

  final String url;
  final double width;

  @override
  State<_LinkPreviewCard> createState() => _LinkPreviewCardState();
}

class _LinkPreviewCardState extends State<_LinkPreviewCard> {
  late final Future<LinkPreview?> _future =
      LinkPreviewService.fetch(widget.url);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<LinkPreview?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _skeleton(context);
        }
        final data = snapshot.data;
        if (data == null) return const SizedBox.shrink();
        return _card(context, data);
      },
    );
  }

  Widget _skeleton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: widget.width,
        height: 104,
        decoration: BoxDecoration(
          color: scheme.surfaceVariant.withOpacity(0.28),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: scheme.outline.withOpacity(0.16)),
        ),
        child: Row(
          children: [
            Container(
              width: 104,
              decoration: BoxDecoration(
                color: scheme.onSurface.withOpacity(0.05),
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(10),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _bar(scheme, 0.55),
                    const SizedBox(height: 8),
                    _bar(scheme, 0.9),
                    const SizedBox(height: 7),
                    _bar(scheme, 0.4),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bar(ColorScheme scheme, double factor) {
    return FractionallySizedBox(
      widthFactor: factor,
      alignment: Alignment.centerLeft,
      child: Container(
        height: 9,
        decoration: BoxDecoration(
          color: scheme.onSurface.withOpacity(0.08),
          borderRadius: BorderRadius.circular(4),
        ),
      ),
    );
  }

  Widget _card(BuildContext context, LinkPreview data) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _LinkBrowserPage(
                  url: data.url,
                  title: data.domain,
                ),
              ),
            );
          },
          onLongPress: () => _openExternal(data.url),
          child: Container(
            width: widget.width,
            // 卡片本身给一个下限：只有一行标题（没有描述、没有缩略图）时
            // 原来会缩成一条窄条，和上面的正文粘在一起；104 高才有「一张卡」的分量。
            constraints: const BoxConstraints(minHeight: 104),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: scheme.surfaceVariant.withOpacity(0.45),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: scheme.outline.withOpacity(0.28)),
            ),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (data.image.startsWith('http'))
                    _thumb(scheme, data.image)
                  else
                    _linkMark(scheme),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            data.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              height: 1.35,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                          if (data.description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              data.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.45,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                          // 标题本身就是域名时不重复写一遍。
                          if (data.title.trim().toLowerCase() !=
                              data.domain.trim().toLowerCase()) ...[
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                Icon(
                                  Icons.public_rounded,
                                  size: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    data.domain,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 没有缩略图时的占位：一枚链接图标。
  ///
  /// 抓不到标题的站点会退化成「域名卡」，只有一行字会显得像加载失败；
  /// 加个图标至少明确「这是一条链接」。
  Widget _linkMark(ColorScheme scheme) {
    return SizedBox(
      width: 64,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.onSurface.withOpacity(0.05),
          borderRadius:
              const BorderRadius.horizontal(left: Radius.circular(10)),
        ),
        child: Icon(
          Icons.link_rounded,
          size: 22,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _thumb(ColorScheme scheme, String image) {
    return SizedBox(
      width: 100,
      child: CachedNetworkImage(
        // 少数站点给的是站内相对路径，统一转绝对地址，避免整块缩略图裂掉。
        imageUrl: resolveAssetUrl(image),
        fit: BoxFit.cover,
        placeholder: (_, __) =>
            Container(color: scheme.onSurface.withOpacity(0.05)),
        errorWidget: (_, __, ___) => Container(
          color: scheme.onSurface.withOpacity(0.05),
          alignment: Alignment.center,
          child: Icon(
            Icons.public_rounded,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  void _openExternal(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// 应用内浏览外链（点预览卡进入），保留浏览器打开入口。
class _LinkBrowserPage extends StatefulWidget {
  const _LinkBrowserPage({Key? key, required this.url, required this.title})
      : super(key: key);

  final String url;
  final String title;

  @override
  State<_LinkBrowserPage> createState() => _LinkBrowserPageState();
}

class _LinkBrowserPageState extends State<_LinkBrowserPage> {
  bool _loading = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 15),
        ),
        actions: [
          IconButton(
            tooltip: '浏览器打开',
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () {
              final uri = Uri.tryParse(widget.url);
              if (uri != null) {
                launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
          ),
        ],
        bottom: _loading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: WebView(
        initialUrl: widget.url,
        javascriptMode: JavascriptMode.unrestricted,
        onWebViewCreated: (_) => WebViewTuning.allowMixedContent(),
        onProgress: (progress) {
          if (progress >= 100 && _loading) {
            setState(() => _loading = false);
          }
        },
        onPageFinished: (_) {
          if (_loading) setState(() => _loading = false);
        },
      ),
    );
  }
}

/// 网盘卡片：标题 + 提取码 + 打开按钮（imeepo 云盘扩展的输出）。
class _CloudCard extends StatelessWidget {
  const _CloudCard({
    Key? key,
    required this.url,
    required this.title,
    required this.password,
    required this.type,
    required this.width,
  }) : super(key: key);

  final String url;
  final String title;
  final String password;
  final String type;
  final double width;

  static const Map<String, String> _typeLabels = {
    'lz': '蓝奏云',
    '123': '123 云盘',
    'ali': '阿里云盘',
    'github': 'GitHub',
    'google': 'Google Drive',
    'one': 'OneDrive',
    'mega': 'MEGA',
    'dropbox': 'Dropbox',
    'mediafire': 'MediaFire',
    'bd': '百度网盘',
    'tx': '腾讯微云',
    'ty': '腾讯微云',
    'ct': '城通网盘',
    'gitee': 'Gitee',
    '360': '360 云盘',
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final typeLabel = _typeLabels[type] ?? '网盘';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Container(
        width: width,
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: scheme.surfaceVariant.withOpacity(0.45),
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: scheme.outline.withOpacity(0.28)),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(9),
              ),
              child:
                  Icon(Icons.cloud_download_outlined, size: 19, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title.isEmpty ? typeLabel : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    password.isEmpty ? typeLabel : '$typeLabel · 提取码 $password',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: () {
                final uri = Uri.tryParse(url);
                if (uri != null) {
                  launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.open_in_new_rounded,
                        size: 13, color: scheme.onPrimary),
                    const SizedBox(width: 4),
                    Text(
                      '打开',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
