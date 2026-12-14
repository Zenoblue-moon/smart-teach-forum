import 'package:flutter/material.dart';

/// 发帖页与回复页共用的「表情」和「更多」两个工具入口。
///
/// 这两个选择器本来只写在发帖页里，回复页工具栏少了这两项，同一个
/// 编辑器在两处的功能却不一致。抽到这里，两页调同一份：表情表、
/// 底部菜单项都只维护一处。
///
/// 只负责「选什么」，不负责「插到哪」——选中的标记原样返回，由调用方
/// 用自己的编辑器插入，两页的插入方式本来就一样。

/// 「＋」菜单里的一项。
class MoreTool {
  const MoreTool(this.label, this.icon, this.marker);

  final String label;
  final IconData icon;
  final String marker;
}

/// 网页版收起来的几个低频格式。折叠块和下标是站点扩展语法，
/// 代码块和分隔线要独占行，所以统一收进「更多」。
const List<MoreTool> moreTools = [
  MoreTool('折叠文本', Icons.expand_more, 'details'),
  MoreTool('代码块', Icons.terminal, '```'),
  MoreTool('分割线', Icons.horizontal_rule, '---'),
  MoreTool('下标', Icons.subscript, 'sub'),
];

/// 常用表情：取自站点 flarum-emoji 扩展内置的 shortcode 表，
/// 按「笑脸 / 手势 / 心与符号 / 物品与庆祝」排布。
const List<String> editorEmojis = [
  '😄',
  '😂',
  '😆',
  '🤣',
  '🙂',
  '🙃',
  '😉',
  '😊',
  '😇',
  '😍',
  '🤩',
  '😘',
  '😗',
  '☺️',
  '😋',
  '😛',
  '😜',
  '😝',
  '🤑',
  '🤭',
  '🤫',
  '🤔',
  '🤐',
  '🤨',
  '😐️',
  '😑',
  '😶',
  '😏',
  '😒',
  '😬',
  '🤥',
  '😌',
  '😔',
  '😪',
  '🤤',
  '😴',
  '😷',
  '🤒',
  '🤕',
  '🤢',
  '🤧',
  '🥵',
  '🥶',
  '🥴',
  '😵',
  '🤯',
  '🥳',
  '😈',
  '👿',
  '👹',
  '💀',
  '👻',
  '👽️',
  '🤖',
  '👋',
  '🤚',
  '👌',
  '🤌',
  '✌️',
  '🤟',
  '🤘',
  '🤙',
  '👈️',
  '👉️',
  '👆️',
  '👇️',
  '👍️',
  '👎️',
  '✊',
  '👊',
  '🤛',
  '👏',
  '🙌',
  '👐',
  '🤝',
  '🙏',
  '✍️',
  '💅',
  '💪',
  '👂️',
  '👃',
  '👀',
  '👁️',
  '🧠',
  '🦵',
  '❤️',
  '💔',
  '💕',
  '💖',
  '💗',
  '💙',
  '💚',
  '💛',
  '💜',
  '🖤',
  '💯',
  '💢',
  '💥',
  '💫',
  '💦',
  '💨',
  '🕳️',
  '💣️',
  '💬',
  '💭',
  '💤',
  '🔥',
  '✨',
  '⭐️',
  '🌟',
  '🎉',
  '🎊',
  '🎈',
  '🎁',
  '👑',
  '🏆️',
  '🔔',
  '📝',
  '📌',
  '🔒️',
  '🔑',
  '🔍️',
  '🔗',
  '🚀',
  '💡',
  '⚠️',
  '❌',
  '❓️',
  '❗️',
  '☕️',
  '🍺',
  '🍰',
  '🎂'
];

/// 弹出表情面板，返回选中的表情，取消时返回 null。
Future<String?> showEmojiPicker(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              children: [
                const Text('表情',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 8,
                mainAxisSpacing: 2,
                crossAxisSpacing: 2,
              ),
              itemCount: editorEmojis.length,
              itemBuilder: (_, i) => InkWell(
                onTap: () => Navigator.pop(ctx, editorEmojis[i]),
                borderRadius: BorderRadius.circular(8),
                child: Center(
                  child: Text(editorEmojis[i],
                      style: const TextStyle(fontSize: 24)),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// 弹出「更多」菜单，返回选中的标记，取消时返回 null。
Future<String?> showMoreTools(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in moreTools)
            ListTile(
              leading: Icon(item.icon),
              title: Text(item.label),
              onTap: () => Navigator.pop(ctx, item.marker),
            ),
        ],
      ),
    ),
  );
}
