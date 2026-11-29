import '../models/post.dart';

/// 话题统计
class TopicStat {
  final String topic; // 不含 # 号
  final int count; // 相关帖子数

  const TopicStat({required this.topic, required this.count});

  String get tag => '#$topic';
}

class TopicUtils {
  TopicUtils._();

  static final RegExp _pattern = RegExp(r'#([^\s#，。,.!?！？、:：;；()（）]+)');

  /// 从正文中提取话题（去重、保持出现顺序）
  static List<String> extract(String content) {
    final result = <String>[];
    for (final m in _pattern.allMatches(content)) {
      final t = m.group(1)?.trim();
      if (t == null || t.isEmpty) continue;
      if (!result.contains(t)) result.add(t);
    }
    return result;
  }

  /// 统计全站话题热度并倒序排列
  static List<TopicStat> rank(List<Post> posts) {
    final map = <String, int>{};
    for (final p in posts) {
      for (final t in extract(p.content)) {
        map[t] = (map[t] ?? 0) + 1;
      }
    }
    // 话题标签字段也计入，避免早期数据没有 # 号
    for (final p in posts) {
      final tag = p.tag;
      if (tag == null || tag.trim().isEmpty) continue;
      if (extract(p.content).contains(tag)) continue;
      map[tag] = (map[tag] ?? 0) + 1;
    }
    final list = map.entries
        .map((e) => TopicStat(topic: e.key, count: e.value))
        .toList()
      ..sort((a, b) => b.count.compareTo(a.count));
    return list;
  }

  /// 帖子是否属于某话题
  static bool belongs(Post post, String? topic) {
    if (topic == null || topic.isEmpty) return true;
    if (post.tag == topic) return true;
    return extract(post.content).contains(topic);
  }
}
