// 快速跳转面板：拖动滑块按楼层定位。
part of '../discussion_page.dart';

/// 快速跳转面板（独立 StatefulWidget，保证拖动时滑块跟手、滚动不打架）。
class _QuickJumpSheet extends StatefulWidget {
  const _QuickJumpSheet({
    required this.total,
    required this.initialFloor,
    required this.yearMonthFor,
    required this.onJump,
    required this.onEarliest,
    required this.onLatest,
  });

  final int total;
  final int initialFloor;
  final String Function(int floor) yearMonthFor;
  final void Function(int floor) onJump;
  final VoidCallback onEarliest;
  final VoidCallback onLatest;

  @override
  State<_QuickJumpSheet> createState() => _QuickJumpSheetState();
}

class _QuickJumpSheetState extends State<_QuickJumpSheet> {
  late int _floor;

  @override
  void initState() {
    super.initState();
    _floor = widget.initialFloor;
  }

  /// 拖动过程中只更新显示，不触发滚动（避免楼层多时频繁跳转卡顿）。
  void _onChanged(double v) {
    final floor = v.round().clamp(1, widget.total);
    if (floor != _floor) setState(() => _floor = floor);
  }

  /// 松手后才真正跳转。
  void _onChangeEnd(double v) {
    final floor = v.round().clamp(1, widget.total);
    setState(() => _floor = floor);
    widget.onJump(floor);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final month = widget.yearMonthFor(_floor);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _option(Icons.keyboard_double_arrow_up, '最早内容', widget.onEarliest),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$_floor',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: scheme.primary,
                  ),
                ),
                Text(
                  ' / ${widget.total} 条',
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
                const Spacer(),
                if (month.isNotEmpty)
                  Text(
                    month,
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            if (widget.total > 1)
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 10),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 20),
                ),
                child: Slider(
                  value: _floor.toDouble().clamp(1, widget.total.toDouble()),
                  min: 1,
                  max: widget.total.toDouble(),
                  // 楼层较少时给予精确刻度；较多时用连续滑块，拖动更顺滑。
                  divisions: widget.total <= 200 ? widget.total - 1 : null,
                  activeColor: scheme.primary,
                  inactiveColor: scheme.onSurface.withOpacity(0.15),
                  onChanged: _onChanged,
                  onChangeEnd: _onChangeEnd,
                ),
              )
            else
              const SizedBox(height: 8),
            const SizedBox(height: 2),
            _option(Icons.keyboard_double_arrow_down, '最新回复', widget.onLatest),
            const SizedBox(height: 4),
            Text(
              '拖动滑块选择楼层，松手后跳转',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant.withOpacity(0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 10),
            Text(label, style: const TextStyle(fontSize: 15)),
          ],
        ),
      ),
    );
  }
}
