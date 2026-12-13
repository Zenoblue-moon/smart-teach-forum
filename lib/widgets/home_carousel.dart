import 'dart:async';

import 'package:flutter/material.dart';

import '../core/design_tokens.dart';
import '../features/forum_info/forum_info_page.dart';
import 'checkin_banner.dart';

/// 首页列表顶部的轮播区：签到横幅 ↔ 「论坛信息」入口，自动轮播、可手滑。
///
/// 签到横幅未登录 / 已隐藏时只有一页（论坛信息），不再轮播。
class HomeCarousel extends StatefulWidget {
  const HomeCarousel({Key? key, this.showCheckin = true}) : super(key: key);

  /// 是否展示签到页：false 时只显示论坛信息入口，不轮播。
  final bool showCheckin;

  @override
  State<HomeCarousel> createState() => _HomeCarouselState();
}

class _HomeCarouselState extends State<HomeCarousel> {
  /// 签到横幅自身报告的可见性（已登录 + 可签到 + 未手动关闭）。
  bool _bannerVisible = false;
  int _index = 1;
  Timer? _timer;

  static const _interval = Duration(seconds: 5);

  /// 真正展示签到页：设置开关开启，且横幅自身可见。
  bool get _showCheckin => widget.showCheckin && _bannerVisible;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  @override
  void didUpdateWidget(HomeCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.showCheckin != oldWidget.showCheckin) {
      // 开关变化只需重启计时器；页码由下方的 Offstage 条件兜底，无需手改。
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    if (!widget.showCheckin) return;
    _timer = Timer.periodic(_interval, (_) {
      if (!mounted || !_bannerVisible) return;
      setState(() => _index = (_index + 1) % 2);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final showCheckin = _showCheckin;

    // 设置里关掉签到时，连横幅本体都不创建，和旧版行为一致：
    // 关掉后首页里彻底没有签到横幅（测试用 skipOffstage:false 也能断言）。
    final checkin = widget.showCheckin
        ? CheckinBanner(
            onVisibilityChanged: (v) {
              if (!mounted || v == _bannerVisible) return;
              setState(() {
                _bannerVisible = v;
                // 横幅可见就切回签到页，隐藏就落到论坛信息页；
                // 否则加载完成后页码停在论坛信息页，签到横幅永远 Offstage。
                _index = v ? 0 : 1;
              });
              _startTimer();
            },
          )
        : null;
    const forumInfo = _ForumInfoEntry();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          alignment: Alignment.topCenter,
          curve: Curves.easeOutCubic,
          child: Stack(
            alignment: Alignment.topCenter,
            children: [
              // 签到页：用 Offstage 保持 State 存活，轮播切走也不重建，
              // 避免每次切回来都重新拉取当前用户导致闪烁。
              if (checkin != null)
                Offstage(
                  offstage: !showCheckin || _index != 0,
                  child: checkin,
                ),
              Offstage(
                offstage: showCheckin && _index != 1,
                child: forumInfo,
              ),
            ],
          ),
        ),
        if (showCheckin) ...[
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 2; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _index
                        ? scheme.primary
                        : scheme.onSurface.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// 「论坛信息」入口卡片：点击进入论坛信息二级页面。
class _ForumInfoEntry extends StatelessWidget {
  const _ForumInfoEntry();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final deep = Color.lerp(scheme.primary, scheme.onSurface, 0.25)!;
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const ForumInfoPage()),
      ),
      child: Container(
        margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [scheme.primary, deep],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.onPrimary.withOpacity(0.18),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.dashboard_outlined,
                color: scheme.onPrimary,
                size: 22,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '论坛信息',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: scheme.onPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '在线用户 · 论坛统计 · 月活榜单 · 社区管理员',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onPrimary.withOpacity(0.88),
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: scheme.onPrimary),
          ],
        ),
      ),
    );
  }
}
