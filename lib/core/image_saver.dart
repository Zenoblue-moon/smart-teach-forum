import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import './logger.dart';

/// 图片保存到系统相册（通过原生 MediaStore 实现，Android 10+ 无需权限）。
class ImageSaver {
  ImageSaver._();

  static const MethodChannel _channel = MethodChannel('smart_teach/save_image');

  /// 下载网络图片并保存到相册；返回是否成功。
  static Future<bool> saveFromUrl(String url) async {
    try {
      final res =
          await http.get(Uri.parse(url)).timeout(const Duration(seconds: 30));
      if (res.statusCode >= 400 || res.bodyBytes.isEmpty) return false;
      return saveBytes(res.bodyBytes, _fileNameFor(url));
    } catch (e, s) {
      AppLogger.instance.swallow('image_saver', 'unknown', e, s);
      return false;
    }
  }

  /// 直接把字节写入相册。
  static Future<bool> saveBytes(List<int> bytes, String filename) async {
    try {
      final ok = await _channel.invokeMethod<bool>('saveImage', {
        'bytes': Uint8List.fromList(bytes),
        'filename': filename,
      });
      return ok ?? false;
    } catch (e, s) {
      AppLogger.instance.swallow('image_saver', 'unknown', e, s);
      return false;
    }
  }

  static String _fileNameFor(String url) {
    var name = url.split('/').last.split('?').first;
    if (name.isEmpty) name = 'image.jpg';
    if (!name.contains('.')) name = '$name.jpg';
    final ts = DateTime.now().millisecondsSinceEpoch;
    return 'zhijiao_${ts}_$name';
  }
}
