import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 日志级别，数值越大越严重。
enum LogLevel {
  debug(0),
  info(1),
  warning(2),
  error(3);

  const LogLevel(this.value);
  final int value;

  String get label {
    switch (this) {
      case LogLevel.debug:
        return 'DEBUG';
      case LogLevel.info:
        return 'INFO';
      case LogLevel.warning:
        return 'WARN';
      case LogLevel.error:
        return 'ERROR';
    }
  }
}

/// 一条日志。
class LogEntry {
  LogEntry(this.time, this.level, this.tag, this.message, this.detail);

  final DateTime time;
  final LogLevel level;
  final String tag;
  final String message;
  final String? detail;

  String get formatted {
    final ts =
        '${time.year.toString().padLeft(4, '0')}-'
        '${time.month.toString().padLeft(2, '0')}-'
        '${time.day.toString().padLeft(2, '0')} '
        '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}:'
        '${time.second.toString().padLeft(2, '0')}.'
        '${time.millisecond.toString().padLeft(3, '0')}';
    final buf = StringBuffer('$ts [${level.label}] $tag: $message');
    if (detail != null && detail!.isNotEmpty) buf.writeln('\n$detail');
    return buf.toString();
  }
}

/// 全局日志：内存保留最近若干条，同时按天落盘，方便反馈 bug 时导出。
///
/// 写文件串行化，避免同一时刻多条日志相互覆盖；文件超过 2 MB 就轮转，
/// 最多留 3 份，免得长期占用存储空间。
class AppLogger {
  AppLogger._();

  static final AppLogger instance = AppLogger._();

  static const int _maxMemory = 500;
  static const int _maxBytes = 2 * 1024 * 1024;
  static const int _maxFiles = 3;

  final List<LogEntry> _entries = <LogEntry>[];
  File? _file;
  Future<void> _writing = Future.value();
  bool _ready = false;

  /// 运行期最低记录级别。
  ///
  /// release 包默认只留 info 及以上，避免调试埋点把日志刷满；
  /// `flutter run` 的调试模式全开，方便排查。
  LogLevel _minLevel =
      kDebugMode ? LogLevel.debug : LogLevel.info;

  /// 各 tag 的记录条数，用于「日志查看页」显示哪个模块最吵。
  final Map<String, int> _tagCounts = <String, int>{};

  LogLevel get minLevel => _minLevel;

  set minLevel(LogLevel level) {
    _minLevel = level;
  }

  /// 各 tag 的累计条数（副本）。
  Map<String, int> get tagCounts => Map<String, int>.unmodifiable(_tagCounts);

  /// 按级别统计的条数，供查看页做概览。
  Map<LogLevel, int> get levelCounts {
    final counts = <LogLevel, int>{
      for (final l in LogLevel.values) l: 0,
    };
    for (final e in _entries) {
      counts[e.level] = (counts[e.level] ?? 0) + 1;
    }
    return counts;
  }

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final logDir = Directory('${dir.path}${Platform.pathSeparator}logs');
      await logDir.create(recursive: true);
      final now = DateTime.now();
      final day = '${now.year}-'
          '${now.month.toString().padLeft(2, '0')}-'
          '${now.day.toString().padLeft(2, '0')}';
      _file = File('${logDir.path}${Platform.pathSeparator}app-$day.log');
      await _rotateIfNeeded();
      i('logger', '日志已启用', detail: _file?.path);
    } catch (e) {
      // 日志系统绝不能把 App 拖垮：写不了文件就只留内存日志。
      debugPrint('AppLogger init failed: $e');
    }
  }

  Future<void> _rotateIfNeeded() async {
    final file = _file;
    if (file == null || !await file.exists()) return;
    if (await file.length() < _maxBytes) return;
    for (var i = _maxFiles - 1; i >= 1; i--) {
      final from = File('${file.path}.$i');
      if (await from.exists()) {
        await from.rename('${file.path}.${i + 1}');
      }
    }
    await file.rename('${file.path}.1');
    _file = File(file.path);
  }

  List<LogEntry> get entries => List<LogEntry>.unmodifiable(_entries);

  /// 供页面复制/分享的完整文本，时间从旧到新。
  String get allText =>
      _entries.map((e) => e.formatted).join('\n');

  void debug(String tag, String message, {String? detail}) =>
      _add(LogLevel.debug, tag, message, detail);

  void i(String tag, String message, {String? detail}) =>
      _add(LogLevel.info, tag, message, detail);

  void w(String tag, String message, {String? detail}) =>
      _add(LogLevel.warning, tag, message, detail);

  void e(String tag, String message, {Object? error, StackTrace? stack}) {
    final detail = StringBuffer();
    if (error != null) detail.writeln(error);
    if (stack != null) detail.writeln(stack);
    _add(LogLevel.error, tag, message,
        detail.isEmpty ? null : detail.toString());
  }

  void _add(LogLevel level, String tag, String message, String? detail) {
    if (level.value < _minLevel.value) return;
    final entry = LogEntry(DateTime.now(), level, tag, message, detail);
    _tagCounts[tag] = (_tagCounts[tag] ?? 0) + 1;
    _entries.add(entry);
    if (_entries.length > _maxMemory) {
      _entries.removeRange(0, _entries.length - _maxMemory);
    }
    final file = _file;
    if (file == null) return;
    final line = '${entry.formatted}\n';
    _writing = _writing.then((_) async {
      try {
        await file.writeAsString(line, mode: FileMode.append, flush: true);
      } catch (_) {
        // 忽略写盘失败：内存日志仍然可用。
      }
    });
  }

  /// 一次性记录「被吞掉的异常」。
  ///
  /// 全项目有几十处 `catch (_) {}` 用来保证非关键功能失败不影响主流程，
  /// 但它们连一行记录都不留，出问题时完全无从下手。统一走这里：不影响
  /// 控制流，只把 tag / 场景 / 异常写进日志。
  void swallow(
    String tag,
    String context,
    Object error, [
    StackTrace? stack,
  ]) {
    _add(LogLevel.warning, tag, '$context（已忽略）',
        stack == null ? '$error' : '$error\n$stack');
  }

  Future<String?> get currentFilePath async => _file?.path;

  Future<void> clear() async {
    _entries.clear();
    final file = _file;
    if (file != null && await file.exists()) {
      await file.writeAsString('');
    }
  }
}
