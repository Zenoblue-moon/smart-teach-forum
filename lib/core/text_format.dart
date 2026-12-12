/// 纯文本处理：去 HTML 标签、列表摘要、板块短名。
///
/// 与 `utils.dart` 的正文预处理管线分开：列表卡片只需要这几个函数，
/// 不必为了一个摘要把整条解析链路一起带进来。
/// 预编译的正则常量。
///
/// Dart 中在方法体内直接写 `RegExp(r'...')` 会在每次调用时新建正则对象，
/// 列表滚动时逐卡片解析 HTML 会造成明显的 GC 压力与卡顿。
final RegExp _reBr = RegExp(r'<br\s*/?>', caseSensitive: false);
final RegExp _rePEnd = RegExp(r'</p>', caseSensitive: false);
final RegExp _reTag = RegExp(r'<[^>]+>');
final RegExp _reNbsp = RegExp(r'&nbsp;');
final RegExp _reAmp = RegExp(r'&amp;');
final RegExp _reLt = RegExp(r'&lt;');
final RegExp _reGt = RegExp(r'&gt;');
final RegExp _reQuot = RegExp(r'&quot;');
final RegExp _reApos = RegExp(r'&#39;');
final RegExp _reNewlines = RegExp(r'\n{3,}');
final RegExp _reWhitespace = RegExp(r'\s+');

/// 去掉 HTML 标签，得到纯文本。
String stripHtml(String html) {
  if (html.isEmpty) return '';
  var text = html
      .replaceAll(_reBr, '\n')
      .replaceAll(_rePEnd, '\n')
      .replaceAll(_reTag, '')
      .replaceAll(_reNbsp, ' ')
      .replaceAll(_reAmp, '&')
      .replaceAll(_reLt, '<')
      .replaceAll(_reGt, '>')
      .replaceAll(_reQuot, '"')
      .replaceAll(_reApos, "'");
  // 折叠连续换行
  text = text.replaceAll(_reNewlines, '\n\n').trim();
  return text;
}

/// 折叠空白为单空格的正文摘要（用于列表卡片，避免多次分配）。
String summarizeForCard(String html) =>
    stripHtml(html).replaceAll(_reWhitespace, ' ').trim();

/// 截取摘要（用于列表卡片）。
String summarize(String html, {int maxLen = 120}) {
  final text = stripHtml(html);
  if (text.length <= maxLen) return text;
  return '${text.substring(0, maxLen)}…';
}

/// 首页卡片用的板块短名。
///
/// 官网板块名偏长（"问题求助专区""经验交流区"），跟在用户名后面会把整行
/// 挤满。这里只做展示层缩写，详情页 / 板块页仍用官方全名。
const Map<String, String> _shortBoardNames = {
  '问题求助专区': '问题求助',
  '资源共享区': '资源共享',
  '经验交流区': '经验交流',
  '活动专区': '活动',
  '灌水区': '灌水',
  '站务版': '站务',
  '其他社区与平台': '其他平台',
};

/// 取板块在首页列表中的短名，没有配置时原样返回。
String shortBoardName(String name) => _shortBoardNames[name] ?? name;
