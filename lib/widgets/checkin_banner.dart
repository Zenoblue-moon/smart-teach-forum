import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/design_tokens.dart';
import '../core/models.dart';
import '../core/services/app_state.dart';
import '../core/services/forum_service.dart';

/// 首页签到横幅（提案中的「顶部渐变欢迎卡」）。
///
/// 状态流转：
/// - 未登录 / 今日已签到 / 已隐藏：不占位，首屏完全归还给内容；
/// - 未签到：大号渐变 CTA 卡（问候语 + 连续天数 + 积分 + 签到按钮）；
/// - 签到成功：收缩为一行轻量状态条，停留 5 秒后自动隐藏。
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

  /// 上一次 build 看到的登录状态：用来发现「刚登录 / 刚退出」。
  bool? _lastLoggedIn;

  @override
  void initState() {
    super.initState();
    _load();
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
    } catch (_) {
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
    final user = _user;
    final canCheckin = user?.canCheckin ?? false;
    final continuous = user?.totalContinuousCheckIn ?? 0;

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

    // 今日已签到（或刚签完）也给一行紧凑状态条：功能得让人看得见，
    // 而且连续天数本身也是信息。从没签到过且扩展没开时不占位。
    final checkedIn = !canCheckin && (_justCheckedIn || continuous > 0);
    final visible =
        !_loading && auth.isLoggedIn && user != null && (canCheckin || checkedIn);

    return AnimatedSize(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: visible
          ? _buildCard(context, auth, user, !canCheckin)
          : const SizedBox(width: double.infinity, height: 0),
    );
  }

  Widget _buildCard(
      BuildContext context, AuthState auth, ForumUser user, bool compact) {
    final scheme = Theme.of(context).colorScheme;
    final continuous = user.totalContinuousCheckIn;
    final deep = Color.lerp(scheme.primary, scheme.onSurface, 0.25)!;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 14 : 18,
        vertical: compact ? 10 : 17,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: compact
              ? [AppTokens.soft(scheme.primary, 0.10),
                 AppTokens.soft(scheme.primary, 0.10)]
              : [scheme.primary, deep],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(compact ? 12 : AppTokens.radiusLg),
        border: compact
            ? Border.all(color: AppTokens.soft(scheme.primary, 0.3))
            : null,
      ),
      child: compact
          ? Row(
              children: [
                Icon(Icons.check_circle, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Text(
                  '今日已签到 · 连续 $continuous 天',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
              ],
            )
          : _buildExpanded(context, auth, scheme, continuous),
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
          right: -34,
          top: -46,
          child: Container(
            width: 130,
            height: 130,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: onPrimary.withOpacity(0.16), width: 16),
            ),
          ),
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
