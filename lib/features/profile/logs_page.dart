import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/logger.dart';

/// 日志查看页：反馈 bug 时在这里筛选并复制日志。
class LogsPage extends StatefulWidget {
  const LogsPage({Key? key}) : super(key: key);

  @override
  State<LogsPage> createState() => _LogsPageState();
}

class _LogsPageState extends State<LogsPage> {
  LogLevel? _level;
  String? _tag;
  String _keyword = '';
  String? _path;
  bool _onlyErrors = false;
  bool _live = true;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    AppLogger.instance.currentFilePath.then((p) {
      if (mounted) setState(() => _path = p);
    });
    // 日志是随时追加的，页面停留期间每 2 秒刷一次，方便边复现边看。
    _ticker = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted && _live) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  List<LogEntry> get _filtered {
    final kw = _keyword.trim().toLowerCase();
    final level = _level;
    return AppLogger.instance.entries.where((e) {
      if (_onlyErrors && e.level.value < LogLevel.warning.value) return false;
      if (level != null && e.level.value < level.value) return false;
      if (_tag != null && e.tag != _tag) return false;
      if (kw.isNotEmpty) {
        final hay = '${e.tag} ${e.message} ${e.detail ?? ''}'.toLowerCase();
        if (!hay.contains(kw)) return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => b.time.compareTo(a.time));
  }

  String _exportText(List<LogEntry> entries) =>
      entries.reversed.map((e) => e.formatted).join('\n');

  Future<void> _copyAll() async {
    final text = _exportText(_filtered);
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制 ${_filtered.length} 条日志')),
    );
  }

  Future<void> _copyOne(LogEntry e) async {
    await Clipboard.setData(ClipboardData(text: e.formatted));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已复制这一条')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final entries = _filtered;
    final counts = AppLogger.instance.levelCounts;
    return Scaffold(
      appBar: AppBar(
        title: const Text('运行日志'),
        actions: [
          IconButton(
            icon: Icon(_live ? Icons.pause_circle_outline : Icons.play_circle_outline),
            tooltip: _live ? '暂停刷新' : '继续刷新',
            onPressed: () => setState(() => _live = !_live),
          ),
          IconButton(
            icon: const Icon(Icons.copy_all_outlined),
            tooltip: '复制当前筛选结果',
            onPressed: _copyAll,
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
          _buildFilters(scheme, counts),
          if (_path != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
              color: scheme.onSurface.withOpacity(0.06),
              child: Text(
                '文件：$_path',
                style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Text(
                      _keyword.isEmpty && _tag == null
                          ? '暂无日志'
                          : '没有匹配的日志',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) =>
                        const Divider(height: 1, thickness: 0.4),
                    itemBuilder: (context, i) =>
                        _buildEntry(entries[i], scheme),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(ColorScheme scheme, Map<LogLevel, int> counts) {
    final tags = AppLogger.instance.tagCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      color: scheme.surface,
      child: Column(
        children: [
          TextField(
            decoration: InputDecoration(
              isDense: true,
              hintText: '搜索关键字 / tag',
              prefixIcon: const Icon(Icons.search, size: 18),
              suffixIcon: _keyword.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close, size: 16),
                      onPressed: () => setState(() => _keyword = ''),
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            ),
            style: const TextStyle(fontSize: 13),
            onChanged: (v) => setState(() => _keyword = v),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip(
                  label: 'WARN+',
                  selected: _onlyErrors,
                  onTap: () => setState(() => _onlyErrors = !_onlyErrors),
                ),
                for (final l in LogLevel.values) ...[
                  const SizedBox(width: 6),
                  _chip(
                    label: '${l.label} ${counts[l] ?? 0}',
                    selected: _level == l,
                    onTap: () => setState(
                      () => _level = _level == l ? null : l,
                    ),
                  ),
                ],
                const SizedBox(width: 12),
                if (tags.isNotEmpty)
                  _chip(
                    label: '全部模块',
                    selected: _tag == null,
                    onTap: () => setState(() => _tag = null),
                  ),
                for (final t in tags.take(8)) ...[
                  const SizedBox(width: 6),
                  _chip(
                    label: '${t.key} ${t.value}',
                    selected: _tag == t.key,
                    onTap: () => setState(
                      () => _tag = _tag == t.key ? null : t.key,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? Theme.of(context).colorScheme.primaryContainer
              : Theme.of(context).colorScheme.onSurface.withOpacity(0.07),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _buildEntry(LogEntry e, ColorScheme scheme) {
    Color color;
    switch (e.level) {
      case LogLevel.error:
        color = scheme.error;
        break;
      case LogLevel.warning:
        color = Colors.orange;
        break;
      case LogLevel.info:
        color = scheme.onSurface;
        break;
      case LogLevel.debug:
        color = scheme.onSurfaceVariant;
        break;
    }
    return InkWell(
      onLongPress: () => _copyOne(e),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
        child: SelectableText(
          e.formatted,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            height: 1.35,
            color: color,
          ),
        ),
      ),
    );
  }
}
