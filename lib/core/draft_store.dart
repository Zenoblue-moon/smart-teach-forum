import 'package:shared_preferences/shared_preferences.dart';

import 'config.dart';

/// 草稿的读写入口。
///
/// 原先每处页面各自拼 `SharedPreferences` 的 key，列表页想知道「这个帖子
/// 有没有草稿」时无从下手。集中到这里以后，查询和删除走同一套规则。
class DraftStore {
  DraftStore._();

  /// 某个讨论下是否存着未发送的回复草稿。
  static Future<bool> hasReplyDraft(String discussionId) async {
    if (discussionId.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(
        '${AppConfig.kDraftReplyPrefix}$discussionId',
      );
      return v != null && v.trim().isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// 删掉某个讨论的回复草稿。
  static Future<void> clearReplyDraft(String discussionId) async {
    if (discussionId.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('${AppConfig.kDraftReplyPrefix}$discussionId');
    } catch (_) {
      // 删不掉就留着，下次还能编辑。
    }
  }

  /// 读草稿原文。
  static Future<String> readReplyDraft(String discussionId) async {
    if (discussionId.isEmpty) return '';
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('${AppConfig.kDraftReplyPrefix}$discussionId') ??
          '';
    } catch (_) {
      return '';
    }
  }
  // ---------------- 发帖草稿（首页「发帖」） ----------------

  /// 是否存着未发布的发帖草稿。
  static Future<bool> hasComposeDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final t = prefs.getString(AppConfig.kDraftComposeTitle) ?? '';
      final c = prefs.getString(AppConfig.kDraftComposeContent) ?? '';
      final g = prefs.getString(AppConfig.kDraftComposeTagIds) ?? '';
      final sub = prefs.getStringList(AppConfig.kDraftComposeSecondaryIds) ??
          const <String>[];
      return t.trim().isNotEmpty ||
          c.trim().isNotEmpty ||
          g.trim().isNotEmpty ||
          sub.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// 清掉发帖草稿（标题、正文、板块选择一起清）。
  static Future<void> clearComposeDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(AppConfig.kDraftComposeTitle);
      await prefs.remove(AppConfig.kDraftComposeContent);
      await prefs.remove(AppConfig.kDraftComposeTagIds);
      await prefs.remove(AppConfig.kDraftComposeSecondaryIds);
      await prefs.remove(AppConfig.kDraftComposeAiSelected);
    } catch (_) {
      // 删不掉就留着。
    }
  }
}
