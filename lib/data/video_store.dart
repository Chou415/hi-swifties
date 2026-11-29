import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/video_item.dart';
import 'api_client.dart';
import 'auth_api.dart';
import 'video_data.dart';

/// 视频仓库：内置示例 + 用户投稿。
///
/// - 配置了后端：从 `/api/videos` 拉取，投稿走服务端
/// - 未配置后端：内置条目 + 本机投稿，持久化到 shared_preferences
///
/// 视频文件不托管，播放统一走外链跳转。
class VideoStore extends ChangeNotifier {
  static const String _kUserVideos = 'user_videos';

  final List<VideoItem> _userItems = [];
  final List<VideoItem> _remoteItems = [];

  bool _remote = false;
  String? _lastError;

  bool get isRemote => _remote;
  String? get lastError => _lastError;

  List<VideoItem> get items => _remote
      ? List.unmodifiable(_remoteItems)
      : [..._userItems, ...VideoData.items];

  Future<void> load() async {
    if (ApiConfig.hasBackend) {
      try {
        await refresh();
        return;
      } catch (e) {
        _lastError = e.toString();
        debugPrint('[VideoStore] 远程加载失败，回退本地：$e');
      }
    }

    final prefs = await SharedPreferences.getInstance();
    _userItems.clear();
    final raw = prefs.getString(_kUserVideos);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(Uri.decodeComponent(raw)) as List<dynamic>;
        _userItems.addAll(
          decoded.map((e) => VideoItem.fromJson(e as Map<String, dynamic>)),
        );
      } catch (_) {
        // 数据损坏时忽略，保证 App 能正常启动
      }
    }
    _remote = false;
    notifyListeners();
  }

  Future<void> refresh() async {
    final data = await ApiClient.instance.get('/api/videos', query: {'limit': 100});
    final list = (data is Map ? data['items'] as List? : null) ?? const [];
    _remoteItems
      ..clear()
      ..addAll(list.map((e) => VideoItem.fromJson((e as Map).cast<String, dynamic>())));
    _remote = true;
    notifyListeners();
  }

  /// 投稿新视频。
  Future<VideoItem> addVideo({
    required String title,
    required VideoType type,
    required String description,
    String url = '',
    String coverAsset = '',
    String duration = '--:--',
    String date = '',
    String source = '粉丝投稿',
  }) async {
    if (ApiConfig.hasBackend) {
      final data = await ApiClient.instance.post('/api/videos', {
        'title': title.trim(),
        'type': type.name,
        'description': description.trim(),
        'url': url.trim(),
        'coverAsset': coverAsset.trim(),
        'duration': duration.trim(),
        'date': date.trim(),
        'source': source.trim(),
      });
      final item = VideoItem.fromJson((data as Map).cast<String, dynamic>());
      _remoteItems.insert(0, item);
      _remote = true;
      notifyListeners();
      return item;
    }

    final now = DateTime.now();
    final item = VideoItem(
      id: 'vid-user-${now.millisecondsSinceEpoch}',
      title: title.trim(),
      description: description.trim(),
      type: type,
      coverAsset: coverAsset.trim().isEmpty
          ? 'assets/banners/eras_collage.jpg'
          : coverAsset,
      url: url.trim(),
      duration: duration.trim().isEmpty ? '--:--' : duration.trim(),
      date: date.trim().isEmpty ? now.year.toString() : date.trim(),
      source: source.trim().isEmpty ? '粉丝投稿' : source.trim(),
    );
    _userItems.insert(0, item);
    await _persist();
    notifyListeners();
    return item;
  }

  /// 全部话题（按出现顺序去重）
  List<String> topics() {
    final result = <String>[];
    for (final v in items) {
      if (!result.contains(v.topic)) result.add(v.topic);
    }
    return result;
  }

  List<VideoItem> byTopic(String? topic) {
    if (topic == null || topic.isEmpty) return items;
    return items.where((v) => v.topic == topic).toList();
  }

  /// 同话题相关视频，排除自身
  List<VideoItem> related(VideoItem item) => items
      .where((v) => v.id != item.id && v.topic == item.topic)
      .toList();

  String playUrl(VideoItem item) => VideoData.playUrl(item);

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kUserVideos,
      Uri.encodeComponent(
        jsonEncode(_userItems.map((e) => e.toJson()).toList()),
      ),
    );
  }
}
