import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/services/app_state.dart';
import 'core/services/image_cache.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // 解码图片的内存缓存从默认 100 MB 收到 64 MB，避免浏览长帖时吃太多内存。
  AppImageCache.configureMemory();

  // 沉浸式：状态栏与系统导航栏透明，内容延伸（edge-to-edge）。
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final auth = AuthState();
  final settings = SettingsState();
  await Future.wait([auth.load(), settings.load()]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: settings),
      ],
      child: const SmartTeachApp(),
    ),
  );

  // 不阻塞首屏：后台检查旧缓存是否超过 80 MB，超了就清掉。
  AppImageCache.trimIfNeeded();
}
