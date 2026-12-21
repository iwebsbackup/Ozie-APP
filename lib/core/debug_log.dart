import 'package:flutter/foundation.dart';

export '../widgets/debug_log_widget.dart' show DebugBoxOverlay, DebugLogPanel;

/// Set to false to hide the on-screen log box (final release).
const bool kShowDebugBox = false;

enum DebugLogLevel { info, warn, error }

class DebugLogEntry {
  final DateTime timestamp;
  final String timeStr;
  final String tag;
  final DebugLogLevel level;
  final String message;

  const DebugLogEntry({
    required this.timestamp,
    required this.timeStr,
    required this.tag,
    required this.level,
    required this.message,
  });

  String get formatted => '$timeStr [$tag] $message';
}

class DebugLog {
  DebugLog._();

  static const int _maxEntries = 400;

  static final ValueNotifier<List<String>> lines =
      ValueNotifier<List<String>>(<String>[]);
  static final ValueNotifier<List<DebugLogEntry>> entries =
      ValueNotifier<List<DebugLogEntry>>(<DebugLogEntry>[]);
  static final ValueNotifier<bool> hasError = ValueNotifier<bool>(false);
  static final ValueNotifier<int> errorCount = ValueNotifier<int>(0);

  static String _formatTime(DateTime d) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  static void _add(DebugLogLevel level, String tag, String msg) {
    final now = DateTime.now();
    final cleanTag = tag.trim().isEmpty ? 'APP' : tag.trim().toUpperCase();
    final entry = DebugLogEntry(
      timestamp: now,
      timeStr: _formatTime(now),
      tag: cleanTag,
      level: level,
      message: msg,
    );

    final nextEntries = List<DebugLogEntry>.from(entries.value)..add(entry);
    if (nextEntries.length > _maxEntries) {
      nextEntries.removeRange(0, nextEntries.length - _maxEntries);
    }
    entries.value = nextEntries;

    final nextLines = List<String>.from(lines.value)..add(entry.formatted);
    if (nextLines.length > _maxEntries) {
      nextLines.removeRange(0, nextLines.length - _maxEntries);
    }
    lines.value = nextLines;

    if (level == DebugLogLevel.error) {
      hasError.value = true;
      errorCount.value = errorCount.value + 1;
    }

    debugPrint('[${entry.tag}] $msg');
  }

  static void log(String msg, {String tag = 'APP'}) {
    _add(DebugLogLevel.info, tag, msg);
  }

  static void warn(String msg, {String tag = 'WARN'}) {
    _add(DebugLogLevel.warn, tag, msg);
  }

  static void error(
    String where,
    Object e, [
    StackTrace? st,
    String tag = 'ERR',
  ]) {
    final stack = st == null
        ? ''
        : '\n${st.toString().split('\n').where((l) => l.trim().isNotEmpty).take(4).join('\n')}';
    _add(DebugLogLevel.error, tag, 'ERROR $where: $e$stack');
  }

  static void clear() {
    entries.value = <DebugLogEntry>[];
    lines.value = <String>[];
    hasError.value = false;
    errorCount.value = 0;
  }

  static String dumpAll() =>
      entries.value.map((e) => e.formatted).join('\n');
}
