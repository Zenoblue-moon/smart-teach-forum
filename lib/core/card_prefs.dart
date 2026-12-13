/// 首页帖子卡片上「板块名」显示的位置。
enum CardTagPosition {
  /// 标题上方，独立一行。
  aboveTitle,

  /// 作者名后方，跟在用户名后面。
  afterAuthor,

  /// 卡片右下角，与浏览数 / 回复数同一行对齐。
  bottomRight,
}

extension CardTagPositionExt on CardTagPosition {
  String get label {
    switch (this) {
      case CardTagPosition.aboveTitle:
        return '标题上方';
      case CardTagPosition.afterAuthor:
        return '名字后方';
      case CardTagPosition.bottomRight:
        return '右下角';
    }
  }
}
