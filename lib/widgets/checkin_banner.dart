import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import '../core/design_tokens.dart';
import '../core/models.dart';
import '../core/services/app_state.dart';
import '../core/services/forum_service.dart';
import '../core/logger.dart';

/// 首页签到横幅（提案中的「顶部渐变欢迎卡」）。
///
/// 状态流转：
/// - 未登录 / 今日已签到 / 已隐藏：不占位，首屏完全归还给内容；
/// - 未签到：大号渐变 CTA 卡（问候语 + 连续天数 + 积分 + 签到按钮）；
/// - 签到成功：收缩为一行轻量状态条；两种形态右上角都有叉，可手动关掉。
///
/// 关掉后记下当天日期（[AppConfig.kCheckinBannerHiddenDate]），当天不再打扰，
/// 第二天重新出现——比「永久关闭」温和，也不至于每天一进来就弹。
///
/// 颜色取自当前 [ColorScheme]，自动适配深浅色与 6 套主题预设。
class CheckinBanner extends StatefulWidget {
  const CheckinBanner({Key? key}) : super(key: key);

  @override
  State<CheckinBanner> createState() => _CheckinBannerState();
}

class _CheckinBannerState extends State<CheckinBanner> {
  ForumUser? _user;
  bool _loading = true;
  bool _checking = false;
  bool _justCheckedIn = false;

  /// 用户今天手动点了叉。
  bool _dismissed = false;

  /// 上一次 build 看到的登录状态：用来发现「刚登录 / 刚退出」。
  bool? _lastLoggedIn;

  @override
  void initState() {
    super.initState();
    _restoreDismissed();
    _load();
  }

  @override
  void dispose() {
    _compactTimer?.cancel();
    super.dispose();
  }

  /// 今天已经关过就保持隐藏；换天自动失效。
  Future<void> _restoreDismissed() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final hidden = prefs.getString(AppConfig.kCheckinBannerHiddenDate);
      if (!mounted || hidden == null) return;
      if (hidden == _today()) setState(() => _dismissed = true);
    } catch (e, s) {
      AppLogger.instance.swallow('checkin_banner', '_restoreDismissed', e, s);
      // 冷启动时读不到就当作没关过，不值得为它报错。
    }
  }

  static String _today() {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  Future<void> _dismiss() async {
    setState(() => _dismissed = true);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(AppConfig.kCheckinBannerHiddenDate, _today());
    } catch (e, s) {
      AppLogger.instance.swallow('checkin_banner', '_dismiss', e, s);
      }
  }

  Future<void> _load() async {
    final auth = context.read<AuthState>();
    // 不卡本地 userId：WebView 登录偶尔只落了 cookie，没有 userId，
    // 但会话本身是好的，照样能问到当前用户。
    if (!auth.isLoggedIn) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    try {
      final user = await ForumService.instance.getCurrentUser();
      if (!mounted) return;
      setState(() {
        _user = user;
        _loading = false;
      });
    } catch (e, s) {
      AppLogger.instance.swallow('checkin_banner', '_load', e, s);
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkIn() async {
    final auth = context.read<AuthState>();
    final user = _user;
    final userId = auth.userId ?? user?.id;
    if (user == null || userId == null || _checking) return;
    setState(() => _checking = true);
    try {
      final updated = await ForumService.instance.checkIn(
        userId,
        continuous: user.canCheckinContinuous,
        currentContinuous: user.totalContinuousCheckIn,
      );
      if (!mounted) return;
      setState(() {
        _user = updated;
        _checking = false;
        _justCheckedIn = true;
      });
      // 签到后的紧凑态展示 5 秒后自动收起，不长期占首屏。
      _compactTimer?.cancel();
      _compactTimer = Timer(const Duration(seconds: 5), () {
        if (!mounted) return;
        setState(() => _autoDismissed = true);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _checking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('签到失败：$e')),
      );
    }
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 6) return '夜深了';
    if (hour < 11) return '早上好';
    if (hour < 14) return '中午好';
    if (hour < 18) return '下午好';
    return '晚上好';
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    final settings = context.watch<SettingsState>();
    final devMode = settings.developerMode;
    final user = _user;
    final canCheckin = user?.canCheckin ?? false;

    // 登录状态变了（刚在 WebView 里登录回来 / 退出登录）就重新拉一次。
    // initState 只拉一次，之后不重试的话，登录后横幅要等冷启动才出现。
    final logged = auth.isLoggedIn;
    if (_lastLoggedIn != null && _lastLoggedIn != logged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _user = null;
          _loading = true;
          _justCheckedIn = false;
        });
        _load();
      });
    }
    _lastLoggedIn = logged;

    // 只有「这一次打开 App 后刚签完」才给一行紧凑状态条，5 秒后收起；
    // 冷启动时今天已经签过就完全不占位。
    //
    // 早先这里还额外判断了 `continuous > 0`，于是已签到的用户每次重开
    // 首页都会再弹一次那条紧凑条——既和本组件「今日已签到不占位」的
    // 设计相反，也确实是用户反馈的那个重复弹出。
    final checkedIn = _justCheckedIn;
    // 开发者模式：不管签没签到都钉在展开态，方便对版式；叉掉也不生效。
    // 未登录时用占位数据预览，否则没数据就没法看版式。
    if (devMode) {
      return AnimatedSize(
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: _buildCard(context, auth, user ?? _previewUser, false),
      );
    }
    final visible = !_loading &&
        !_dismissed &&
        !_autoDismissed &&
        auth.isLoggedIn &&
        user != null &&
        (canCheckin || checkedIn);

    return AnimatedSize(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: visible
          ? _buildCard(context, auth, user, !canCheckin)
          : const SizedBox(width: double.infinity, height: 0),
    );
  }

  /// 开发者模式下的占位用户：只为让展开态有内容可排版。
  static final ForumUser _previewUser = ForumUser.fromJson(const {
    'id': 'preview',
    'attributes': {
      'username': 'preview',
      'displayName': '预览用户',
      'totalContinuousCheckIn': 19,
      'canCheckin': true,
    },
  });

  Widget _buildCard(
      BuildContext context, AuthState auth, ForumUser user, bool compact) {
    final scheme = Theme.of(context).colorScheme;
    final continuous = user.totalContinuousCheckIn;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      // 卡片整体略往右上收：左右留白比原先窄一点，上边距比原先小，
      // 视觉上离标题栏更近，不再显得往下沉、往左偏。
      margin: EdgeInsets.fromLTRB(compact ? 16 : 12, compact ? 12 : 8,
          compact ? 16 : 12, 0),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 18,
        // 展开态上内边距比下内边距小，内容重心略提起来。
        vertical: compact ? 6 : 14,
      ),
      decoration: BoxDecoration(
        color: compact
            ? AppTokens.soft(scheme.primary, 0.14)
            : scheme.primary,
        borderRadius: BorderRadius.circular(compact ? 12 : AppTokens.radiusLg),
      ),
      child: compact
          ? Row(
              children: [
                Icon(Icons.check_circle, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '今日已签到 · 连续 $continuous 天',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                ),
                _closeButton(scheme.primary),
              ],
            )
          : _buildExpanded(context, auth, scheme, continuous),
    );
  }

  /// 右上角关闭按钮：横幅是可选的提示，得让用户能自己收起来。
  Widget _closeButton(Color color) {
    return InkResponse(
      onTap: _dismiss,
      radius: 18,
      child: Tooltip(
        message: '关闭',
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: Icon(
            Icons.close_rounded,
            size: 16,
            color: color.withOpacity(0.8),
          ),
        ),
      ),
    );
  }

  Widget _buildExpanded(BuildContext context, AuthState auth,
      ColorScheme scheme, int continuous) {
    final onPrimary = scheme.onPrimary;
    final name = (auth.displayName?.isNotEmpty ?? false)
        ? auth.displayName!
        : (auth.username ?? '朋友');

    return Stack(
      children: [
        // 右上角装饰同心圆（提案视觉）
        Positioned(
          right: -28,
          top: -38,
          child: Container(
            width: 130,
            height: 130,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: onPrimary.withOpacity(0.16), width: 16),
            ),
          ),
        ),
        // 叉按钮固定在右上角，不随问候语文字流移动。
        Positioned(
          right: 4,
          top: 4,
          child: _closeButton(onPrimary),
        ),
        Column(
          // 高度跟着内容走：放进 Column / Expanded 时也不会把整屏撑满。
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${_greeting()}，',
                  style: TextStyle(
                                  fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: onPrimary,
                  ),
                ),
                Flexible(
                  child: Text(
                    '$name 👋',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: onPrimary,
                    ),
                  ),
                ),
                // 右上角已被 Positioned 叉按钮占用，这里留等宽占位，
                // 避免长名字被 Ellipsis 后仍压到叉上。
                const SizedBox(width: 26),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              '连续签到 $continuous 天 · 今日可领 +5 积分',
              style: TextStyle(
                fontSize: 12.5,
                color: onPrimary.withOpacity(0.88),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              height: 34,
              child: ElevatedButton.icon(
                onPressed: _checking ? null : _checkIn,
                icon: _checking
                    ? SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.primary,
                        ),
                      )
                    : Icon(Icons.event_available, size: 16, color: scheme.primary),
                label: Text(
                  _checking ? '签到中…' : '签到领积分 +5',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: scheme.primary,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  primary: onPrimary,
                  onPrimary: scheme.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTokens.radiusPill),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
  /// 点击签到后紧凑态已展示，5 秒后自动收起的标志。
  bool _autoDismissed = false;

  /// 紧凑态自动关闭计时器。
  Timer? _compactTimer;
