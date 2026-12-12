import 'package:flutter/material.dart';

import 'models.dart';

/// 板块图标解析：把官网（Flarum）配置的 FontAwesome 图标语义映射为
/// Flutter 内置的 Material 图标，避免引入 FontAwesome 字体增大安装包。
///
/// 优先级：官网 icon 字段 → slug 精确匹配 → 名称关键词 → 默认图标。
class TagIcons {
  const TagIcons._();

  /// 官网 FontAwesome 类名（去掉 fa- 前缀）→ Material 图标。
  static const Map<String, IconData> _fa = {
    'scale-balanced': Icons.gavel, // 规范
    'calendar': Icons.calendar_month, // 课表软件
    'pen': Icons.edit, // 屏幕批注软件
    'person-chalkboard': Icons.school, // 技术分享
    'briefcase': Icons.work, // 站务版
    'shower': Icons.shower, // 灌水区
    'bullhorn': Icons.campaign, // 公告
    'screwdriver-wrench': Icons.construction, // 综合辅助工具
    'question': Icons.help_outline, // 问题求助专区
    'boxes-stacked': Icons.inventory_2, // 资源共享区
    'comments': Icons.forum, // 经验交流区
    'ruler': Icons.straighten, // 论坛规则
    'splotch': Icons.palette, // 活动专区
    'bolt': Icons.flash_on, // 支持库
    'tools': Icons.build, // 规范工具
    'robot': Icons.smart_toy, // AI 生成
    'globe': Icons.public, // 其他社区与平台
    'poo': Icons.delete_forever, // 化粪池
  };

  /// 官网未配置图标的子项目，按 slug 精确匹配（覆盖主要软件项目）。
  static const Map<String, IconData> _bySlug = {
    // 课表软件
    'classisland': Icons.calendar_month,
    'class-widgets': Icons.widgets,
    'examaware': Icons.assignment,
    'ECS': Icons.laptop,
    'csescloud': Icons.cloud_done,
    // 屏幕批注软件
    'inkways': Icons.draw,
    'inkeys': Icons.brush,
    'ink-canvas-plus': Icons.brush,
    'ica': Icons.palette,
    'ic': Icons.edit,
    'icc-ce': Icons.edit,
    'zenotate': Icons.draw,
    // 规范
    'cses': Icons.description,
    'supporter': Icons.flash_on,
    'schemaTools': Icons.build,
    // 综合辅助工具
    'zongzitek': Icons.dashboard,
    'stickyhomeworks2': Icons.sticky_note_2,
    'assignsticker': Icons.sticky_note_2,
    'hugoaura': Icons.auto_awesome,
    'classworks': Icons.apps,
    'orbiboard': Icons.tablet,
    'ice': Icons.account_balance,
    'qnbf': Icons.school,
    'secrandom': Icons.shuffle,
    'dlass': Icons.school,
    'classwindow': Icons.desktop_windows,
    'kazuha': Icons.theater_comedy,
    'classscreenlock': Icons.lock,
    'LanMountainDesktop': Icons.desktop_windows,
    'MornheIsland': Icons.landscape,
    'CNEL': Icons.menu_book,
    // 站务版
    'announcement': Icons.campaign,
    'forum-rules': Icons.straighten,
  };

  /// 名称关键词兜底。
  static const List<MapEntry<String, IconData>> _byName = [
    MapEntry('课表', Icons.calendar_month),
    MapEntry('批注', Icons.edit),
    MapEntry('规范', Icons.description),
    MapEntry('作业', Icons.assignment),
    MapEntry('工具', Icons.build),
    MapEntry('桌面', Icons.desktop_windows),
    MapEntry('云', Icons.cloud),
    MapEntry('锁', Icons.lock),
    MapEntry('公告', Icons.campaign),
    MapEntry('规则', Icons.straighten),
    MapEntry('教程', Icons.menu_book),
    MapEntry('指南', Icons.menu_book),
  ];

  static const IconData fallback = Icons.topic;

  /// 官网/仓库提取的真实项目 logo（透明底 PNG，位于 assets/tag_icons/）。
  /// key 为板块 slug，value 为资源路径。父板块（分类）不使用真实图标，
  /// 沿用 FontAwesome → Material 语义映射。
  static const Map<String, String> _logos = {
    'classisland': 'assets/tag_icons/classisland.png',
    'class-widgets': 'assets/tag_icons/class-widgets.png',
    'examaware': 'assets/tag_icons/examaware.png',
    'ECS': 'assets/tag_icons/ECS.png',
    'csescloud': 'assets/tag_icons/csescloud.png',
    'inkways': 'assets/tag_icons/inkways.png',
    'inkeys': 'assets/tag_icons/inkeys.png',
    'ink-canvas-plus': 'assets/tag_icons/ink-canvas-plus.png',
    'ica': 'assets/tag_icons/ica.png',
    'ic': 'assets/tag_icons/ic.png',
    'icc-ce': 'assets/tag_icons/icc-ce.png',
    'zenotate': 'assets/tag_icons/ic.png', // 基于 Ink-Canvas 生态
    'cses': 'assets/tag_icons/cses.png',
    'supporter': 'assets/tag_icons/cses.png',
    'schemaTools': 'assets/tag_icons/cses.png',
    'zongzitek': 'assets/tag_icons/zongzitek.png',
    'stickyhomeworks2': 'assets/tag_icons/stickyhomeworks2.png',
    'assignsticker': 'assets/tag_icons/assignsticker.png',
    'hugoaura': 'assets/tag_icons/hugoaura.png',
    'classworks': 'assets/tag_icons/classworks.png',
    'orbiboard': 'assets/tag_icons/orbiboard.png',
    'ice': 'assets/tag_icons/ice.png',
    'qnbf': 'assets/tag_icons/ice.png', // 班辅工具同生态
    'secrandom': 'assets/tag_icons/secrandom.png',
    'classwindow': 'assets/tag_icons/classwindow.png',
    'kazuha': 'assets/tag_icons/kazuha.png',
    'classscreenlock': 'assets/tag_icons/classscreenlock.png',
    'LanMountainDesktop': 'assets/tag_icons/LanMountainDesktop.png',
    'MornheIsland': 'assets/tag_icons/classisland.png', // ClassIsland 生态
    'CNEL': 'assets/tag_icons/CNEL.png',
  };

  /// 返回板块对应的真实 logo 资源路径；返回 null 表示用 Material 图标兜底。
  static String? logoOf(Tag tag) => _logos[tag.slug];

  /// 按 FontAwesome 类名取图标（用于正文里的板块标签，那里只有 `fa-xxx`）。
  ///
  /// 入参允许是 `bullhorn`、`fa-bullhorn`，也允许是完整的
  /// `icon fas fa-bullhorn`；解析不到时返回 [fallback]。
  static IconData fromFaClass(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    final tokens = trimmed.split(RegExp(r'\s+'));
    for (final token in tokens.reversed) {
      if (!token.startsWith('fa-')) continue;
      final matched = _fa[token.substring(3)];
      if (matched != null) return matched;
    }
    // 传进来的可能已经是去掉前缀的键名。
    return _fa[trimmed] ?? fallback;
  }

  /// 取板块图标。
  static IconData of(Tag tag) {
    // 1) 官网配置的 FontAwesome 图标
    final icon = tag.icon.trim();
    if (icon.isNotEmpty) {
      // 形如 "fas fa-calendar" / "fa  fa-question" / "fa-solid fa-globe"
      final token = icon.split(RegExp(r'\s+')).last;
      if (token.startsWith('fa-')) {
        final key = token.substring(3);
        final matched = _fa[key];
        if (matched != null) return matched;
      }
    }

    // 2) slug 精确匹配
    final bySlug = _bySlug[tag.slug];
    if (bySlug != null) return bySlug;

    // 3) 名称关键词
    for (final e in _byName) {
      if (tag.name.contains(e.key)) return e.value;
    }

    return fallback;
  }
}
