import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../logger.dart';

/// 全 App 共用的图片缓存。
///
/// `cached_network_image` 默认缓存最多 200 个文件，而且没有字节上限；
/// 论坛图片一张动辄几 MB，攒一阵就能把「存储占用」顶到 300 MB 以上。
/// 这里保留原来的缓存目录（升级后不会多复制一份），但收紧三条：
/// - 最多 60 个文件，超出后按最久未使用淘汰；
/// - 7 天没碰过的图片自动过期；
/// - 每次冷启动最多检查一次，磁盘超过 80 MB 就整包清掉。
class AppImageCache {
  AppImageCache._();

  static const int maxObjects = 60;
  static const int maxDiskBytes = 80 * 1024 * 1024;
  static const String _lastTrimKey = 'image_cache_last_trim';

  /// 沿用 DefaultCacheManager 的目录与数据库，旧缓存继续复用，不另起一套。
  static final BaseCacheManager manager = CacheManager(
    Config(
      DefaultCacheManager.key,
      stalePeriod: const Duration(days: 7),
      maxNrOfCacheObjects: maxObjects,
    ),
  );

  /// Flutter 的解码图片内存缓存默认 100 MB / 1000 张，对论坛浏览太奢侈。
  static void configureMemory() {
    final cache = PaintingBinding.instance.imageCache;
    cache.maximumSizeBytes = 64 * 1024 * 1024;
    cache.maximumSize = 100;
  }

  /// 手动清理入口（以后设置页加按钮时可直接用）。
  static Future<void> clear() => manager.emptyCache();

  /// 冷启动时兜底：超过字节上限就清空。一天最多扫一次目录，不拖慢启动。
  static Future<void> trimIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final last = prefs.getInt(_lastTrimKey) ?? 0;
      const day = 24 * 60 * 60 * 1000;
      if (now - last < day) return;

      final temp = await getTemporaryDirectory();
      final dir = Directory('${temp.path}/${DefaultCacheManager.key}');
      var bytes = 0;
      if (await dir.exists()) {
        await for (final entity
            in dir.list(recursive: true, followLinks: false)) {
          if (entity is File) bytes += await entity.length();
        }
      }

      if (bytes > maxDiskBytes) await manager.emptyCache();
      await prefs.setInt(_lastTrimKey, now);
    } catch (e, s) {
      AppLogger.instance.swallow('image_cache', 'unknown', e, s);
      // 清缓存失败不影响启动；下次再试。
    }
  }
}
