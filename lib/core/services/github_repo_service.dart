import 'dart:convert';

import 'package:http/http.dart' as http;
import '../logger.dart';

/// GitHub 仓库的补充信息（描述 / star / 主语言）。
///
/// 页面先按链接本身渲染（owner/repo 一定能显示），这些字段是异步补上的，
/// 网络不通时只是少两行字，不会让卡片变成空白。
class GithubRepoInfo {
  const GithubRepoInfo({
    required this.description,
    required this.stars,
    required this.language,
  });

  final String description;
  final int stars;
  final String language;
}

class GithubRepoService {
  GithubRepoService._();

  static final Map<String, Future<GithubRepoInfo?>> _cache =
      <String, Future<GithubRepoInfo?>>{};

  /// 取仓库信息；失败返回 null（同样进缓存，滚动来回不重复请求）。
  static Future<GithubRepoInfo?> fetch(String owner, String repo) {
    final key = '${owner.toLowerCase()}/${repo.toLowerCase()}';
    return _cache.putIfAbsent(key, () => _request(owner, repo));
  }

  static Future<GithubRepoInfo?> _request(String owner, String repo) async {
    try {
      final res = await http.get(
        Uri.parse('https://api.github.com/repos/$owner/$repo'),
        headers: const <String, String>{
          'Accept': 'application/vnd.github+json',
        },
      ).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;

      final map = jsonDecode(utf8.decode(res.bodyBytes));
      if (map is! Map) return null;

      final description = map['description'];
      final stars = map['stargazers_count'];
      final language = map['language'];
      return GithubRepoInfo(
        description: description is String
            ? description.replaceAll(RegExp(r'\s+'), ' ').trim()
            : '',
        stars: stars is num ? stars.toInt() : 0,
        language: language is String ? language : '',
      );
    } catch (e, s) {
      AppLogger.instance.swallow('github_repo_service', 'unknown', e, s);
      return null;
    }
  }
}
