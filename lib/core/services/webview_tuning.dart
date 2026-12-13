import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../logger.dart';

/// WebView 播放调优。
///
/// 正文里的网易云播放页走 https，但音频直链是 `http://m*.music.126.net/…`，
/// Android WebView 默认按混合内容（mixed content）拦截，表现就是「点了播放
/// 没声音/一直转圈」。webview_flutter 2.0.4 没有暴露 mixedContentMode，
/// 只能通过原生通道放开（见 MainActivity.relaxWebViews）。
///
/// 同一个通道顺带处理 WebView 的背景色：2.0.4 没有 setBackgroundColor，
/// 而默认白底在深色模式下会先闪一块白（页面还没绘制出来的那一下）。
class WebViewTuning {
  WebViewTuning._();

  static const MethodChannel _channel = MethodChannel('smart_teach/webview');

  /// WebView 是刚创建时才加入视图树，这里做几次重试，避免第一次遍历找不到。
  ///
  /// [backgroundColor] 传了就把 WebView 自身底色改成它（深色模式下消白闪）。
  static Future<void> allowMixedContent({Color? backgroundColor}) async {
    for (var i = 0; i < 3; i++) {
      try {
        await _channel.invokeMethod<bool>('allowMixedContent', {
          if (backgroundColor != null) 'backgroundColor': backgroundColor.value,
        });
      } catch (e, s) {
        AppLogger.instance.swallow('webview_tuning', 'unknown', e, s);
        // 桌面 / 测试环境没有该通道，忽略。
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }
}
