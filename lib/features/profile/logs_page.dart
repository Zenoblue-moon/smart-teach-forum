import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/logger.dart';

/// 日志查看页：反馈 bug 时在这里复制完整日志。
class LogsPage extends StatefulWidget {
  const LogsPage({Key? key}) : super(key: key);

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  LogLevel? _level;
  String? _path;

  @override
  void initState() {
    super.initState();
    AppLogger.instance.currentFilePath.then((p) {
      if (mounted) setState(() => _path = p);
    });
  }

  List<LogEntry> get _entries {
    final all = AppLogger.instance.entries;
    final level = _level;
    if (level == null) return all.reversed.toList();
    return all.where((e) => e.level.value >= level.value).toList().reversed.toList();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: AppLogger.instance.allText));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('日志已复制，可直接粘贴发给我')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _entries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('运行日志'),
        actions: [
          PopupMenuButton<LogLevel?>(
            onSelected: (v) => setState(() => _level = v),
            itemBuilder: (context) => [
              const PopupMenuItem(value: null, child: Text('全部级别')),
              for (final l in LogLevel.values)
                PopupMenuItem(value: l, child: Text(l.label)),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(child: Text(_level?.label ?? '全部')),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.copy_all_outlined),
            tooltip: '复制全部',
            onPressed: _copy,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: '清空',
            onPressed: () async {
              await AppLogger.instance.clear();
              if (mounted) setState(() {});
            },
          ),
        ],
      ),
      body: Column(
        children: [
          if (_path != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              color: scheme.onSurface.withOpacity(0.06),
              child: Text(
                '文件：$_path',
                style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
              ),
            ),
          Expanded(
            child: entries.isEmpty
                ? const Center(child: Text('暂无日志'))
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final e = entries[i];
                      Color color;
                      switch (e.level) {
                        case LogLevel.error:
                          color = scheme.error;
                          break;
                        case LogLevel.warning:
                          color = Colors.orange;
                          break;
                        default:
                          color = scheme.onSurfaceVariant;
                      }
                      return SelectableText(
                        e.formatted,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          color: color,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
