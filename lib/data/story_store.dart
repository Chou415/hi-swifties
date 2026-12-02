import 'package:flutter/foundation.dart';

import '../models/story.dart';
import 'api_client.dart';
import 'auth_api.dart';

/// 故事仓库：拉 24 小时内的故事，按用户分组给首页圆圈用。
class StoryStore extends ChangeNotifier {
  final List<Story> _items = [];
  bool _remote = false;
  String? _lastError;

  List<Story> get all => List.unmodifiable(_items);
  bool get isRemote => _remote;
  String? get lastError => _lastError;

  Future<void> load() async {
    if (!ApiConfig.hasBackend) return;
    try {
      final data = await ApiClient.instance.get('/api/stories');
      final items = (data is Map ? data['items'] as List? : null) ?? const [];
      _items
        ..clear()
        ..addAll(
          items.map((e) => Story.fromJson((e as Map).cast<String, dynamic>())),
        );
      _remote = true;
      _lastError = null;
      notifyListeners();
    } catch (e) {
      _lastError = e.toString();
      debugPrint('[StoryStore] 加载失败：$e');
    }
  }

  /// 按作者分组，最新发布的人排在最前面
  List<StoryGroup> get groups {
    final map = <String, List<Story>>{};
    for (final s in _items.where((s) => s.active)) {
      map.putIfAbsent(s.userId, () => []).add(s);
    }
    final list = map.entries.map((e) {
      final stories = e.value
        ..sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));
      final last = stories.last;
      return StoryGroup(
        userId: e.key,
        userName: last.userName,
        avatar: last.avatar,
        stories: stories.reversed.toList(),
      );
    }).toList();
    list.sort((a, b) => (b.latest.createdAt ?? DateTime(0))
        .compareTo(a.latest.createdAt ?? DateTime(0)));
    return list;
  }

  StoryGroup? groupOf(String userId) {
    for (final g in groups) {
      if (g.userId == userId) return g;
    }
    return null;
  }

  Future<Story> publish({required String mediaUrl, required String text}) async {
    final data = await ApiClient.instance.post('/api/stories', {
      'mediaUrl': mediaUrl,
      'text': text,
    });
    final story = Story.fromJson((data as Map).cast<String, dynamic>());
    _items.insert(0, story);
    notifyListeners();
    return story;
  }
}
