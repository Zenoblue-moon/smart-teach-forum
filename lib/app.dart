import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';

import 'core/design_tokens.dart';
import 'core/services/app_state.dart';
import 'core/theme_presets.dart';
import 'features/shell/main_shell.dart';

class SmartTeachApp extends StatelessWidget {
  const SmartTeachApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsState>();

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        return MaterialApp(
          title: '智教联盟论坛',
          debugShowCheckedModeBanner: false,
          locale: const Locale('zh', 'CN'),
          supportedLocales: const [Locale('zh', 'CN'), Locale('en', 'US')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          themeMode: settings.themeMode,
          theme: _buildTheme(Brightness.light, settings, lightDynamic),
          darkTheme: _buildTheme(Brightness.dark, settings, darkDynamic),
          home: const MainShell(),
        );
      },
    );
  }

  ThemeData _buildTheme(
    Brightness brightness,
    SettingsState settings,
    ColorScheme? dynamicScheme,
  ) {
    final isDark = brightness == Brightness.dark;
    final preset = settings.themePreset;

    final ColorScheme scheme;
    if (settings.dynamicColor && dynamicScheme != null) {
      scheme = dynamicScheme;
    } else {
      scheme = ColorScheme.fromSeed(
        seedColor: preset.primary,
        brightness: brightness,
      ).copyWith(
        primary: preset.primary,
        onPrimary: _onColor(preset.primary),
        secondary: preset.secondary,
        onSecondary: _onColor(preset.secondary),
        tertiary: preset.tertiary,
        onTertiary: _onColor(preset.tertiary),
      );
    }

    final tabLabel = _tabLabelColor(scheme, isDark);

    // 深浅色明度分级：深色不再单纯反色，而是用背景 / 卡片 / 抬升三层明度。
    final surface = isDark ? const Color(0xFF141614) : const Color(0xFFF6F8F6);
    final cardColor = isDark ? const Color(0xFF1E211E) : Colors.white;
    final elevated = isDark ? const Color(0xFF262A26) : Colors.white;
    final borderColor = isDark ? Colors.white12 : const Color(0xFFE4EAE4);

    final baseText = Typography.material2021(platform: TargetPlatform.android)
        .black
        .apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface);

    // 标题用衬线字体，正文保持无衬线，形成提案里的「衬线标题 + 精致正文」。
    final serifTitle = baseText.titleLarge?.copyWith(
      fontFamily: AppTokens.serifFont,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.3,
    );
    final serifHeadline = baseText.headlineSmall?.copyWith(
      fontFamily: AppTokens.serifFont,
      fontWeight: FontWeight.w700,
      letterSpacing: -0.5,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: surface,
      pageTransitionsTheme: _transitions(settings.pageTransition),
      tabBarTheme: TabBarTheme(
        labelColor: tabLabel,
        unselectedLabelColor: scheme.onSurfaceVariant,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
        indicator: UnderlineTabIndicator(
          borderSide: BorderSide(color: scheme.primary, width: 2.5),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: isDark ? const Color(0xFF1A1D1A) : Colors.white,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: (baseText.titleMedium ?? const TextStyle()).copyWith(
          fontFamily: AppTokens.serifFont,
          fontWeight: FontWeight.w700,
          fontSize: 17,
          color: scheme.onSurface,
        ),
        systemOverlayStyle: isDark
            ? SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.light,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: Brightness.light,
              )
            : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness: Brightness.dark,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarIconBrightness: Brightness.dark,
              ),
      ),
      cardTheme: CardTheme(
        color: cardColor,
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          side: BorderSide(color: borderColor, width: 0.8),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: borderColor,
        thickness: 0.8,
      ),
      snackBarTheme:
          const SnackBarThemeData(behavior: SnackBarBehavior.floating),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: elevated,
        selectedItemColor: scheme.primary,
        unselectedItemColor: scheme.onSurfaceVariant,
      ),
      textTheme: baseText.copyWith(
        titleLarge: serifTitle,
        headlineSmall: serifHeadline,
      ),
    );
  }

  /// 根据颜色亮度返回对比度足够的文字色（深色配白字，浅色配黑字）。
  Color _onColor(Color color) {
    return ThemeData.estimateBrightnessForColor(color) == Brightness.dark
        ? Colors.white
        : Colors.black;
  }

  /// Tab 选中标签色：保留主题色相，但保证在浅色/深色背景下都清晰可读。
  ///
  /// Flutter 3.0 的 TabBar 默认取 `primaryTextTheme` 的颜色（等于 onPrimary），
  /// 浅色模式下会变成白色，因此在主题层显式指定可读的颜色。
  Color _tabLabelColor(ColorScheme scheme, bool isDark) {
    final base = scheme.primary;
    final hsl = HSLColor.fromColor(base);
    final lightness = hsl.lightness;
    if (isDark) {
      // 深色背景需要足够亮的文字。
      if (lightness < 0.55) {
        return hsl.withLightness(0.62).toColor();
      }
      return base;
    }
    // 浅色背景需要足够深的文字。
    if (lightness > 0.45) {
      return hsl.withLightness(0.40).toColor();
    }
    return base;
  }

  PageTransitionsTheme _transitions(PageTransitionType type) {
    PageTransitionsBuilder builder;
    switch (type) {
      case PageTransitionType.fadeUpwards:
        builder = const FadeUpwardsPageTransitionsBuilder();
        break;
      case PageTransitionType.openUpwards:
        builder = const OpenUpwardsPageTransitionsBuilder();
        break;
      case PageTransitionType.zoom:
        builder = const ZoomPageTransitionsBuilder();
        break;
      case PageTransitionType.slide:
        builder = const CupertinoPageTransitionsBuilder();
        break;
      case PageTransitionType.fade:
        builder = const _FadePageTransitionsBuilder();
        break;
    }
    return PageTransitionsTheme(builders: {
      for (final platform in TargetPlatform.values) platform: builder,
    });
  }
}

/// 纯淡入淡出过渡。
class _FadePageTransitionsBuilder extends PageTransitionsBuilder {
  const _FadePageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(opacity: animation, child: child);
  }
}
