import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_teach_client/core/services/image_cache.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('解码图片内存缓存压到 64 MB / 100 张', () {
    final cache = PaintingBinding.instance.imageCache;
    final oldBytes = cache.maximumSizeBytes;
    final oldCount = cache.maximumSize;
    addTearDown(() {
      cache.maximumSizeBytes = oldBytes;
      cache.maximumSize = oldCount;
    });

    AppImageCache.configureMemory();

    expect(cache.maximumSizeBytes, 64 * 1024 * 1024);
    expect(cache.maximumSize, 100);
  });

  test('磁盘缓存有明确的对象数与字节上限', () {
    expect(AppImageCache.maxObjects, 60);
    expect(AppImageCache.maxDiskBytes, 80 * 1024 * 1024);
  });

  test('缓存目录不可用时清理失败不影响启动', () async {
    // 测试环境没有 path_provider 通道，方法内部必须吞掉异常。
    await expectLater(AppImageCache.trimIfNeeded(), completes);
  });
}
