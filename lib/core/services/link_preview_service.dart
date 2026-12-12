import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config.dart';

/// 一条外链的预览信息（对应论坛 datlechin-link-preview 扩展）。
class LinkPreview {
  const LinkPreview({
    required this.url,
    required this.siteName,
    required this.title,
    required this.description,
    required this.image,
  });

  final String url;
  final String siteName;
  final String title;
  final String description;
  final String image;

  /// 站点名优先，拿不到时退回域名（`github.com` 这种）。
  String get domain {
    if (siteName.isNotEmpty) return siteName;
    final host = Uri.tryParse(url)?.host ?? '';
    if (host.isEmpty) return url;
    return host.startsWith('www.') ? host.substring(4) : host;
  }
}

/// 链接预览抓取。
///
/// 论坛网页版由前端调用 `GET /api/datlechin-link-preview?url=` 拿标题 / 描述 /
/// 缩略图，客户端没有 DOM 也就没有这一步——补上它，正文里的外链才不会只剩
/// 一行光秃秃的蓝色文字。
///
/// 服务端抓取本身有 5 秒 curl 超时，这里再兜一层，避免请求挂住整页渲染。
class LinkPreviewService {
  LinkPreviewService._();

  static final Map<String, Future<LinkPreview?>> _cache =
      <String, Future<LinkPreview?>>{};

  /// 取预览；失败返回 null（同样进缓存，滚动来回不会反复重试）。
  static Future<LinkPreview?> fetch(String url) {
    final key = url.trim();
    if (key.isEmpty) return Future<LinkPreview?>.value();
    return _cache.putIfAbsent(key, () => _request(key));
  }

  /// 仅供测试：塞一条固定结果，免得测试真的去打论坛接口。
  @visibleForTesting
  static void debugSeed(String url, LinkPreview preview) {
    _cache[url.trim()] = Future<LinkPreview?>.value(preview);
  }

  static Future<LinkPreview?> _request(String url) async {
    try {
      final uri =
          Uri.parse('${AppConfig.apiUrl}/datlechin-link-preview').replace(
        queryParameters: <String, String>{'url': url},
      );
      final res = await http.get(uri, headers: const <String, String>{
        'Accept': 'application/json',
      }).timeout(const Duration(seconds: 9));
      if (res.statusCode != 200) return null;

      final map = jsonDecode(utf8.decode(res.bodyBytes));
      if (map is! Map) return null;
      if (map['error'] != null) return null;

      final siteName = _text(map['site_name']);
      final description = _text(map['description']);
      final image = _text(map['image']);
      final title = _text(map['title']);

      // 有些站点（SPA、开了反爬的）接口照样返回 200，但标题、描述、图全空。
      // 这时退化成一张「域名卡」：至少让人知道这里有个链接、能点进去；
      // 完全不认识域名才放弃。
      if (title.isEmpty) {
        final host = _hostOf(url);
        if (host.isEmpty) return null;
        return LinkPreview(
          url: url,
          siteName: siteName,
          title: host,
          description: '',
          image: '',
        );
      }

      // 标题就是域名 / 链接本身，又没有描述和图：卡片只会把正文里的链接
      // 再抄一遍（很多 SPA 的 <title> 就是域名），不如不出。
      if (_isBareTitle(title, url, siteName) &&
          description.isEmpty &&
          image.isEmpty) {
        return null;
      }

      return LinkPreview(
        url: url,
        siteName: siteName,
        title: title,
        description: description,
        image: image,
      );
    } catch (_) {
      return null;
    }
  }

  /// 取域名（去掉 www.），拿不到时返回空串。
  static String _hostOf(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  /// 判断标题是否只是「域名 / 链接本身」这种没有信息量的内容。
  @visibleForTesting
  static bool isBareTitle(String title, String url, String siteName) =>
      _isBareTitle(title, url, siteName);

  static bool _isBareTitle(String title, String url, String siteName) {
    String norm(String value) => value
        .toLowerCase()
        .replaceAll(RegExp(r'^https?://'), '')
        .replaceAll(RegExp(r'/+$'), '')
        .trim();

    final t = norm(title);
    if (t.isEmpty) return true;
    final host = norm(Uri.tryParse(url)?.host ?? '');
    if (host.isNotEmpty && (t == host || t == norm(url))) return true;
    if (siteName.isNotEmpty && t == norm(siteName)) return true;
    return false;
  }

  static String _text(dynamic value) {
    if (value is! String) return '';
    return value.replaceAll(RegExp(r'\s+'), ' ').trim();
  }
}
