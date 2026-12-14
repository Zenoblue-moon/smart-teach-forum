// 让列表项滚出缓存区后仍保留已布局高度，避免总高度被重新估算。
part of '../discussion_page.dart';

/// 让列表项在滚出缓存区后仍保留已布局的高度。
///
/// ListView 对「没构建过」的项按平均值估算高度，对构建过的项用实测高度。
/// 楼层高矮差别很大（纯文字两百多，带图带引用的能到七八百），一旦某项
/// 被回收，它的实测高度就丢了、退回估算值——总高度于是在 21000 和 8600
/// 之间反复重算（手机上实测日志就是这样），画面表现为「滑着滑着内容整体
/// 跳动 / 像被复位」。
///
/// AutomaticKeepAlive 让 viewport 为这些项保留 element，实测高度不再丢，
/// 总高度稳定，位置也就稳定了。
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
