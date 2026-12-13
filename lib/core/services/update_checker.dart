import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../logger.dart';

/// 比较两个版本号（忽略 v 前缀与非数字字符），返回 -1 / 0 / 1。
int compareVersions(String a, String b) {
  List<int> parse(String v) {
    return v
        .replaceAll(RegExp(r'[^0-9.]'), '')
        .split('.')
        .map((e) => int.tryParse(e) ?? 0)
        .toList();
  }

  final pa = parse(a);
  final pb = parse(b);
  final len = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < len; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x < y ? -1 : 1;
  }
  return 0;
}

/// 检查更新结果。
class UpdateResult {
  UpdateResult({
    required this.latestVersion,
    required this.releaseUrl,
    this.notes = '',
  });

  final String latestVersion;
  final String releaseUrl;
  final String notes;

  bool get hasUpdate =>
      compareVersions(AppConfig.versionName, latestVersion) < 0;
}

/// 通过 GitHub Releases 检查更新。
class UpdateChecker {
  static Future<UpdateResult?> check() async {
    try {
      final res = await http.get(
        Uri.parse(
            'https://api.github.com/repos/${AppConfig.githubRepo}/releases/latest'),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return null;
      final json =
          jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      final tag = json['tag_name']?.toString() ?? '';
      if (tag.isEmpty) return null;
      return UpdateResult(
        latestVersion: tag,
        releaseUrl: json['html_url']?.toString() ?? '',
        notes: json['body']?.toString() ?? '',
      );
    } catch (e, s) {
      AppLogger.instance.swallow('update_checker', 'parse', e, s);
      return null;
    }
  }
}
