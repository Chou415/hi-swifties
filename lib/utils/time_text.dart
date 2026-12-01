/// 时间展示：把 ISO 时间换成中文相对时间，避免列表里全是「刚刚」。
///
/// 规则：1 分钟内「刚刚」、1 小时内「N 分钟前」、24 小时内「N 小时前」、
/// 昨天「昨天 21:30」、今年「11月30日」、更早「2025年11月30日」。
String relativeTime(DateTime? time, {String fallback = ''}) {
  if (time == null) return fallback;
  final now = DateTime.now();
  final local = time.toLocal();
  final diff = now.difference(local);
  if (diff.isNegative && diff.inMinutes > -2) {
    return fallback.isEmpty ? '刚刚' : fallback;
  }
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24) return '${diff.inHours} 小时前';

  final today = DateTime(now.year, now.month, now.day);
  final thatDay = DateTime(local.year, local.month, local.day);
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  if (thatDay == today.subtract(const Duration(days: 1))) {
    return '昨天 $hh:$mm';
  }
  if (local.year == now.year) return '${local.month}月${local.day}日';
  return '${local.year}年${local.month}月${local.day}日';
}

/// 宽松解析后端可能给的各种时间字符串。
DateTime? parseTime(dynamic raw) {
  if (raw == null) return null;
  if (raw is DateTime) return raw;
  final text = raw.toString().trim();
  if (text.isEmpty) return null;
  return DateTime.tryParse(text);
}
