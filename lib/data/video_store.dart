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
  static const String _kLiked = 'video_liked_ids';
  static const String _kBookmarked = 'video_bookmark_ids';

  final List<VideoItem> _userItems = [];
  final List<VideoItem> _remoteItems = [];

  final Set<String> _liked = {};
  final Set<String> _bookmarked = {};

  bool _remote = false;
  String? _lastError;

  bool get isRemote => _remote;
  String? get lastError => _lastError;

  /// 全部视频（已合并本机点赞/收藏状态）
  List<VideoItem> get items {
    final base = _remote
        ? List<VideoItem>.from(_remoteItems)
        : <VideoItem>[..._userItems, ...VideoData.items];
    return base
        .map((v) => v.copyWith(
              liked: _liked.contains(v.id) || v.liked,
              bookmarked: _bookmarked.contains(v.id) || v.bookmarked,
            ))
        .toList();
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _liked
      ..clear()
      ..addAll(prefs.getStringList(_kLiked) ?? const []);
    _bookmarked
      ..clear()
      ..addAll(prefs.getStringList(_kBookmarked) ?? const []);

    if (ApiConfig.hasBackend) {
      try {
        await refresh();
        return;
      } catch (e) {
        _lastError = e.toString();
        debugPrint('[VideoStore] 远程加载失败，回退本地：$e');
      }
    }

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
    final data =
        await ApiClient.instance.get('/api/videos', query: {'limit': 200});
    final list = (data is Map ? data['items'] as List? : null) ?? const [];
    _remoteItems
      ..clear()
      ..addAll(list
          .map((e) => VideoItem.fromJson((e as Map).cast<String, dynamic>())));
    _remote = true;
    notifyListeners();
  }

  VideoItem? byId(String id) {
    for (final v in items) {
      if (v.id == id) return v;
    }
    return null;
  }

  /// 删除自己发布的视频：在线由后端鉴权（只能删自己的），离线删本机记录。
  Future<void> deleteMyVideo(String videoId) async {
    if (ApiConfig.hasBackend) {
      await ApiClient.instance.post('/api/videos/$videoId/delete', {});
      _remoteItems.removeWhere((v) => v.id == videoId);
    } else {
      _userItems.removeWhere((v) => v.id == videoId);
      await _persist();
    }
    notifyListeners();
  }

  /// 沉浸流顺序：按发布时间倒序（新投稿在前），内置条目按原顺序垫后
  List<VideoItem> feedOrder() => items;

  /// 只看已关注作者的视频
  List<VideoItem> byAuthors(Set<String> authorIds) =>
      items.where((v) => authorIds.contains(v.authorId)).toList();

  /// 投稿新视频（含水印、字幕、参数）。
  Future<VideoItem> addVideo({
    required String title,
    required VideoType type,
    required String description,
    String url = '',
    String coverAsset = '',
    String duration = '--:--',
    String date = '',
    String source = '粉丝投稿',
    String authorId = '',
    String authorName = 'Swifties',
    String authorAvatar = '',
    String ratio = '9:16',
    String quality = '1080p',
    double speed = 1.0,
    String watermarkText = '',
    WatermarkPosition watermarkPosition = WatermarkPosition.bottomLeft,
    double watermarkOpacity = 0.65,
    double watermarkSize = 14,
    List<VideoSubtitle> subtitles = const [],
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
        'authorId': authorId,
        'authorName': authorName,
        'authorAvatar': authorAvatar,
        'ratio': ratio,
        'quality': quality,
        'speed': speed,
        'watermarkText': watermarkText.trim(),
        'watermarkPosition': watermarkPosition.name,
        'watermarkOpacity': watermarkOpacity,
        'watermarkSize': watermarkSize,
        'subtitles': subtitles.map((e) => e.toJson()).toList(),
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
      authorId: authorId,
      authorName: authorName,
      authorAvatar: authorAvatar,
      ratio: ratio,
      quality: quality,
      speed: speed,
      watermarkText: watermarkText.trim(),
      watermarkPosition: watermarkPosition,
      watermarkOpacity: watermarkOpacity,
      watermarkSize: watermarkSize,
      subtitles: subtitles,
    );
    _userItems.insert(0, item);
    await _persist();
    notifyListeners();
    return item;
  }

  /// 点赞 / 取消点赞，返回最新状态
  Future<bool> toggleLike(String id) async {
    final on = !_liked.contains(id);
    if (on) {
      _liked.add(id);
    } else {
      _liked.remove(id);
    }
    notifyListeners();
    await _persistFlags();
    if (ApiConfig.hasBackend) {
      // 失败不阻断交互，下一次刷新会以服务端为准
      try {
        await ApiClient.instance
            .post('/api/videos/$id/like', {'liked': on});
      } catch (e) {
        debugPrint('[VideoStore] 点赞同步失败：$e');
      }
    }
    return on;
  }

  /// 收藏 / 取消收藏
  Future<bool> toggleBookmark(String id) async {
    final on = !_bookmarked.contains(id);
    if (on) {
      _bookmarked.add(id);
    } else {
      _bookmarked.remove(id);
    }
    notifyListeners();
    await _persistFlags();
    return on;
  }

  bool isLiked(String id) => _liked.contains(id);
  bool isBookmarked(String id) => _bookmarked.contains(id);

  /// 计数展示：已点赞时 +1，给用户即时反馈
  int likeCountOf(VideoItem v) =>
      v.likes + (isLiked(v.id) && !v.liked ? 1 : 0);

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

  Future<void> _persistFlags() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kLiked, _liked.toList());
    await prefs.setStringList(_kBookmarked, _bookmarked.toList());
  }
}
