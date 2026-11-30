import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';

/// 签到数据本地存储（论坛本身没有签到接口，签到记录保存在本机）。
class CheckinStore {
  static Future<List<String>> _load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getStringList(AppConfig.kCheckinDates) ?? [];
  }

  static Future<void> _save(List<String> dates) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(AppConfig.kCheckinDates, dates);
  }

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// 某天是否已签到。
  static Future<bool> hasCheckedIn(DateTime day) async {
    final dates = await _load();
    return dates.contains(_key(day));
  }

  /// 累计签到天数。
  static Future<int> totalDays() async {
    final set = (await _load()).toSet();
    return set.length;
  }

  /// 连续签到天数（今天未签时从昨天往前数，仍算连续）。
  static Future<int> continuousDays() async {
    final set = (await _load()).toSet();
    var count = 0;
    var day = DateTime.now();
    if (!set.contains(_key(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    while (set.contains(_key(day))) {
      count++;
      day = day.subtract(const Duration(days: 1));
    }
    return count;
  }

  /// 执行签到（幂等：同一天只记一次）。
  static Future<void> checkIn() async {
    final dates = await _load();
    final key = _key(DateTime.now());
    if (!dates.contains(key)) {
      dates.add(key);
      await _save(dates);
    }
  }
}

/// 弹出签到面板。
Future<void> showCheckinSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (_) => const CheckinSheet(),
  );
}

class CheckinSheet extends StatefulWidget {
  const CheckinSheet({Key? key}) : super(key: key);

  @override
  State<CheckinSheet> createState() => _CheckinSheetState();
}

class _CheckinSheetState extends State<CheckinSheet> {
  bool _checkedIn = false;
  int _continuous = 0;
  int _total = 0;
  List<bool> _week = List.filled(7, false);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final checkedIn = await CheckinStore.hasCheckedIn(now);
    final continuous = await CheckinStore.continuousDays();
    final total = await CheckinStore.totalDays();

    final week = <bool>[];
    for (var i = 6; i >= 0; i--) {
      final day = now.subtract(Duration(days: i));
      week.add(await CheckinStore.hasCheckedIn(day));
    }
    if (!mounted) return;
    setState(() {
      _checkedIn = checkedIn;
      _continuous = continuous;
      _total = total;
      _week = week;
    });
  }

  Future<void> _onCheckIn() async {
    await CheckinStore.checkIn();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    const weekdays = ['一', '二', '三', '四', '五', '六', '日'];

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '每日签到',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _metric(context, '连续签到', '$_continuous', '天'),
                Container(
                  width: 1,
                  height: 40,
                  margin: const EdgeInsets.symmetric(horizontal: 28),
                  color: scheme.onSurface.withOpacity(0.12),
                ),
                _metric(context, '累计签到', '$_total', '天'),
              ],
            ),
            const SizedBox(height: 20),
            // 近 7 天签到状态
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 7; i++)
                  _dayCell(
                    context,
                    weekdays[(now.weekday + i - 6) % 7],
                    _week[i],
                  ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _checkedIn ? null : _onCheckIn,
                icon: Icon(
                  _checkedIn ? Icons.check_circle : Icons.event_available,
                ),
                label: Text(_checkedIn ? '今日已签到' : '签到'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _metric(
      BuildContext context, String label, String value, String unit) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Text(label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.bold,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 2),
            Text(unit,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant)),
          ],
        ),
      ],
    );
  }

  Widget _dayCell(BuildContext context, String weekday, bool checked) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: checked
                ? scheme.primary
                : scheme.surfaceVariant.withOpacity(0.5),
          ),
          child: Icon(
            checked ? Icons.check : Icons.circle_outlined,
            size: 18,
            color: checked ? Colors.white : scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(weekday,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
      ],
    );
  }
}
