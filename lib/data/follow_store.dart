import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/post.dart';
import '../models/video_item.dart';
import 'api_client.dart';
import 'auth_api.dart';

/// 一条关注关系：当前用户 → 某个作者。
class Follow {
  final String authorId;
  final String authorName;
  final String time;

  const Follow({
    required this.authorId,
    required this.authorName,
    required this.time,
  });

  factory Follow.fromJson(Map<String, dynamic> json) => Follow(
        authorId: json['authorId']?.toString() ?? '',
        authorName: json['authorName'] as String? ?? '',
        time: json['time'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'authorId': authorId,
        'authorName': authorName,
        'time': time,
      };
}

/// 关注关系仓库。
///
/// - 本地始终落盘，未登录 / 离线也能用
/// - 后端可用时同步到 `follows`，并把"谁关注了我"变成消息推送
class FollowStore extends ChangeNotifier {
  static const String _kFollows = 'user_follows';
  static const String _kFollowers = 'user_followers';

  final List<Follow> _follows = [];
  /// 关注我的粉丝（用于关注页的消息提示）
  final List<Follow> _followers = [];

  List<Follow> get follows => List.unmodifiable(_follows);
  List<Follow> get followers => List.unmodifiable(_followers);

  Set<String> get followedIds => _follows.map((f) => f.authorId).toSet();
  Set<String> get followedNames => _follows.map((f) => f.authorName).toSet();

  bool isFollowing(String authorId, [String? authorName]) =>
      _follows.any((f) =>
          (authorId.isNotEmpty && f.authorId == authorId) ||
          (authorName != null && authorName.isNotEmpty && f.authorName == authorName));

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _follows
      ..clear()
      ..addAll(_decode(prefs.getString(_kFollows)).map(Follow.fromJson));
    _followers
      ..clear()
      ..addAll(_decode(prefs.getString(_kFollowers)).map(Follow.fromJson));

    if (ApiConfig.hasBackend) {
      try {
        await refresh();
      } catch (e) {
        debugPrint('[FollowStore] 远端关注拉取失败，使用本地：$e');
      }
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    final data = await ApiClient.instance.get('/api/follows');
    if (data is Map) {
      final following = data['following'] as List? ?? const [];
      final followers = data['followers'] as List? ?? const [];
      _follows
        ..clear()
        ..addAll(following
            .map((e) => Follow.fromJson((e as Map).cast<String, dynamic>())));
      _followers
        ..clear()
        ..addAll(followers
            .map((e) => Follow.fromJson((e as Map).cast<String, dynamic>())));
      notifyListeners();
    }
  }

  /// 关注 / 取关，返回关注后的状态
  Future<bool> toggle({
    required String authorId,
    required String authorName,
  }) async {
    final index = _follows.indexWhere((f) =>
        (authorId.isNotEmpty && f.authorId == authorId) ||
        (authorName.isNotEmpty && f.authorName == authorName));

    final following = index < 0;
    if (following) {
      _follows.add(Follow(
        authorId: authorId,
        authorName: authorName,
        time: '刚刚',
      ));
    } else {
      _follows.removeAt(index);
    }
    notifyListeners();
    await _persist();

    if (ApiConfig.hasBackend) {
      try {
        await ApiClient.instance.post('/api/follows', {
          'authorId': authorId,
          'authorName': authorName,
          'following': following,
        });
      } catch (e) {
        debugPrint('[FollowStore] 关注同步失败：$e');
      }
    }
    return following;
  }

  /// 消息推送：粉丝里出现我还没看过的新关注
  List<Follow> recentFollowers({int hours = 72}) => _followers;

  /// 关注页只展示已关注作者的帖子
  List<Post> postsOf(List<Post> posts) {
    if (_follows.isEmpty) return const [];
    final ids = followedIds;
    final names = followedNames;
    return posts
        .where((p) =>
            ids.contains(p.authorId) || names.contains(p.authorName))
        .toList();
  }

  /// 关注页只展示已关注作者的视频
  List<VideoItem> videosOf(List<VideoItem> videos) {
    if (_follows.isEmpty) return const [];
    final ids = followedIds;
    final names = followedNames;
    return videos
        .where((v) =>
            ids.contains(v.authorId) || names.contains(v.authorName))
        .toList();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kFollows,
      Uri.encodeComponent(jsonEncode(_follows.map((e) => e.toJson()).toList())),
    );
    await prefs.setString(
      _kFollowers,
      Uri.encodeComponent(
          jsonEncode(_followers.map((e) => e.toJson()).toList())),
    );
  }

  List<Map<String, dynamic>> _decode(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(Uri.decodeComponent(raw)) as List<dynamic>;
      return list.map((e) => (e as Map).cast<String, dynamic>()).toList();
    } catch (_) {
      return [];
    }
  }
}
