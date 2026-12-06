import 'dart:collection';

import 'package:flutter/foundation.dart';

/// 一条诊断记录：谁、什么时候、因为什么失败。
class DiagEntry {
  final DateTime at;
  final String tag;
  final String message;

  const DiagEntry(this.at, this.tag, this.message);

  String get line {
    final t = at;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)} [$tag] $message';
  }
}

/// 轻量诊断日志：只放内存、只留最近 200 条。
///
/// 线上出问题时用户只要点「诊断日志 → 复制」发过来，
/// 就能看到是哪一步失败（选图、转码、读取、上传、鉴权），
/// 不用再靠一句「头像传不上去」猜。
class DiagLog {
  DiagLog._();

  static const int _cap = 200;
  static final Queue<DiagEntry> _items = Queue<DiagEntry>();

  static int get length => _items.length;

  static void add(String tag, String message) {
    final msg = message.trim();
    if (msg.isEmpty) return;
    _items.addLast(DiagEntry(DateTime.now(), tag, msg));
    while (_items.length > _cap) {
      _items.removeFirst();
    }
    debugPrint('[diag][$tag] $msg');
  }

  /// 清空（用户反馈完可以把痕迹去掉）
  static void clear() => _items.clear();

  static List<DiagEntry> get entries => _items.toList();

  static String dump({int limit = _cap}) {
    final list = entries;
    final start = list.length <= limit ? 0 : list.length - limit;
    final buf = StringBuffer();
    buf.writeln('Hi, Swifties 诊断日志 · ${list.length} 条（最近 ${list.length - start} 条）');
    for (final e in list.sublist(start)) {
      buf.writeln(e.line);
    }
    if (list.isEmpty) buf.writeln('（暂无记录）');
    return buf.toString();
  }
}
