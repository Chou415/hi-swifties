import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/post.dart';
import 'api_client.dart';
import 'auth_api.dart';
import 'post_data.dart';

/// 帖子仓库。
///
/// - 配置了后端：从 `/api/posts` 拉取，发帖 / 点赞 / 收藏实时写回服务端
/// - 未配置后端：沿用 shared_preferences，内置示例帖 + 本机发帖
///
/// 对外方法签名保持不变，页面无需感知数据来自哪里。
class PostStore extends ChangeNotifier {
  static const String _kUserPosts = 'user_posts';
  static const String _kLiked = 'post_liked_ids';
  static const String _kBookmarked = 'post_bookmarked_ids';

  final List<Post> _posts = [];
  final Set<String> _liked = {};
  final Set<String> _bookmarked = {};

  /// 服务端下发的真实计数（覆盖模型里的静态值）
  final Map<String, int> _likes = {};
  final Map<String, int> _bookmarks = {};

  bool _remote = false;
  String? _lastError;

  /// 最近一次点赞/收藏失败的原因，页面取走后清理
  String? _actionError;
  String? takeActionError() {
    final e = _actionError;
    _actionError = null;
    return e;
  }

  bool get _loggedIn => (ApiClient.instance.token ?? '').isNotEmpty;

  /// 帖子列表刷新后回传各帖评论数，供 CommentStore 展示
  void Function(Map<String, int> totals)? onCommentTotals;

  List<Post> get posts => List.unmodifiable(_posts);
  bool get isRemote => _remote;
  String? get lastError => _lastError;

  /// 上一次远程加载是否失败（页面据此展示"网络异常 + 重试"）
  bool get hasLoadError => _lastError != null;

  Future<void> load() async {
    if (ApiConfig.hasBackend) {
      // 远端一次失败很可能只是网络抖动，先重试一次再报错
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          await refresh();
          return;
        } catch (e) {
          _lastError = e.toString();
          debugPrint('[PostStore] 远程加载失败(${attempt + 1}/2)：$e');
          if (attempt == 0) {
            await Future<void>.delayed(const Duration(seconds: 1));
          }
        }
      }
      // 接了后端就不要再静默回退成内置示例帖，交给页面提示"网络异常 + 重试"
      notifyListeners();
      return;
    }
    await _loadLocal();
  }

  /// 手动刷新（下拉刷新 / 发帖后重载都可调用）
  Future<void> refresh() async {
    final data = await ApiClient.instance.get('/api/posts', query: {'limit': 50});
    final items = (data is Map ? data['items'] as List? : null) ?? const [];

    // 先解析到临时集合，全部成功后再整体替换，避免中途出错把已有列表清空
    final freshPosts = <Post>[];
    final freshLiked = <String>{};
    final freshBookmarked = <String>{};
    final freshLikes = <String, int>{};
    final freshBookmarks = <String, int>{};
    final totals = <String, int>{};

    for (final raw in items) {
      final map = (raw as Map).cast<String, dynamic>();
      final post = Post.fromJson(map);
      freshPosts.add(post);
      if (map['liked'] == true) freshLiked.add(post.id);
      if (map['bookmarked'] == true) freshBookmarked.add(post.id);
      freshLikes[post.id] = (map['likes'] as num?)?.toInt() ?? post.likes;
      freshBookmarks[post.id] =
          (map['bookmarks'] as num?)?.toInt() ?? post.bookmarks;
      totals[post.id] = (map['comments'] as num?)?.toInt() ?? 0;
    }

    _posts
      ..clear()
      ..addAll(freshPosts);
    _liked
      ..clear()
      ..addAll(freshLiked);
    _bookmarked
      ..clear()
      ..addAll(freshBookmarked);
    _likes
      ..clear()
      ..addAll(freshLikes);
    _bookmarks
      ..clear()
      ..addAll(freshBookmarks);

    _remote = true;
    _lastError = null;
    onCommentTotals?.call(totals);
    notifyListeners();
  }

  Future<void> _loadLocal() async {
    final prefs = await SharedPreferences.getInstance();
    _posts
      ..clear()
      ..addAll(PostData.posts);
    try {
      _posts.addAll(
          _decodeList(prefs.getString(_kUserPosts)).map((e) => Post.fromJson(e)));
    } catch (_) {
      // 本机发帖记录损坏时仅保留内置示例帖
    }
    _liked
      ..clear()
      ..addAll(prefs.getStringList(_kLiked) ?? const []);
    _bookmarked
      ..clear()
      ..addAll(prefs.getStringList(_kBookmarked) ?? const []);
    _likes.clear();
    _bookmarks.clear();
    _remote = false;
    notifyListeners();
  }

  /// 发帖后立刻回读服务端，确认这条真进了库。
  /// 读请求本身失败（网络抖动）时只记录，不阻断；读成功但查不到才判定失败。
  Future<void> _confirmSaved(String postId) async {
    try {
      final data = await ApiClient.instance.get('/api/posts', query: {'limit': 50});
      final items = (data is Map ? data['items'] as List? : null) ?? const [];
      final found = items.any((e) => e is Map && e['id'] == postId);
      if (!found) {
        throw Exception('帖子没有保存到服务器，请检查网络后重试');
      }
    } catch (e) {
      if (e is Exception && '$e'.contains('没有保存到服务器')) rethrow;
      debugPrint('[PostStore] 发帖回读失败（不阻断）：$e');
    }
  }

  /// 发布新帖子，插到列表最前面。
  Future<Post> addPost({
    required String authorName,
    required String content,
    String? tag,
    String layout = 'auto',
    List<String> images = const [],
  }) async {
    if (ApiConfig.hasBackend) {
      final data = await ApiClient.instance.post('/api/posts', {
        'content': content,
        'tag': tag,
        'layout': layout,
        'images': images,
      });
      final map = (data as Map).cast<String, dynamic>();
      final post = Post.fromJson(map);
      // 回读确认：服务端真的存下了这条再显示成功，避免"发完看着在、重开就没了"
      await _confirmSaved(post.id);
      _posts.insert(0, post);
      _likes[post.id] = (map['likes'] as num?)?.toInt() ?? 0;
      _bookmarks[post.id] = (map['bookmarks'] as num?)?.toInt() ?? 0;
      _remote = true;
      onCommentTotals?.call({post.id: (map['comments'] as num?)?.toInt() ?? 0});
      notifyListeners();
      return post;
    }

    final prefs = await SharedPreferences.getInstance();
    final post = Post(
      id: 'post-${DateTime.now().millisecondsSinceEpoch}',
      authorName: authorName,
      authorAvatar: 'assets/avatars/avatar_1.png',
      time: '刚刚',
      content: content,
      images: images,
      tag: tag,
      layout: layout,
      likes: 0,
      comments: 0,
      bookmarks: 0,
      createdAt: DateTime.now(),
    );
    _posts.insert(0, post);
    await _persistUserPosts(prefs);
    notifyListeners();
    return post;
  }

  List<Post> byTag(String? tag) {
    if (tag == null || tag == '全部') return _posts;
    return _posts.where((p) => p.tag == tag).toList();
  }

  /// 删除自己发布的帖子：在线由后端鉴权（只能删自己的），离线删本机记录。
  Future<void> deleteMyPost(String postId) async {
    if (ApiConfig.hasBackend) {
      await ApiClient.instance.post('/api/posts/$postId/delete', {});
    }
    _posts.removeWhere((p) => p.id == postId);
    _likes.remove(postId);
    _bookmarks.remove(postId);
    if (!ApiConfig.hasBackend) {
      final prefs = await SharedPreferences.getInstance();
      await _persistUserPosts(prefs);
    }
    notifyListeners();
  }

  // —— 点赞 / 收藏 ——

  bool isLiked(String postId) => _liked.contains(postId);

  bool isBookmarked(String postId) => _bookmarked.contains(postId);

  /// 服务端返回的 likes 已经含本人，不能再 +1；只有纯本地帖子才需要补自己那一下
  int likesOf(Post post) => _likes[post.id] ??
      (post.likes + (_remote ? 0 : (isLiked(post.id) ? 1 : 0)));

  int bookmarksOf(Post post) => _bookmarks[post.id] ??
      (post.bookmarks + (_remote ? 0 : (isBookmarked(post.id) ? 1 : 0)));

  /// 切换点赞，返回切换后是否已赞。
  /// 在线模式先本地翻转（乐观更新）再对齐服务端，失败自动回滚。
  Future<bool> toggleLike(String postId) async {
    if (ApiConfig.hasBackend) {
      if (!_loggedIn) {
        _actionError = '先登录再点赞';
        notifyListeners();
        return isLiked(postId);
      }
      final wasLiked = _liked.contains(postId);
      final beforeCount = _likes[postId];

      if (wasLiked) {
        _liked.remove(postId);
      } else {
        _liked.add(postId);
      }
      if (beforeCount != null) {
        _likes[postId] = math.max(0, beforeCount + (wasLiked ? -1 : 1));
      }
      notifyListeners();

      try {
        final data = await ApiClient.instance.post('/api/posts/$postId/like');
        final map = data is Map ? data : const {};
        final likedNow = map['liked'] == true;
        if (likedNow) {
          _liked.add(postId);
        } else {
          _liked.remove(postId);
        }
        final count = (map['likes'] as num?)?.toInt();
        if (count != null) _likes[postId] = count;
        notifyListeners();
        return likedNow;
      } on ApiException catch (e) {
        // 回滚到点击前的状态
        if (wasLiked) {
          _liked.add(postId);
        } else {
          _liked.remove(postId);
        }
        if (beforeCount != null) _likes[postId] = beforeCount;
        _lastError = e.message;
        _actionError = e.message;
        notifyListeners();
        return wasLiked;
      }
    }

    if (!_liked.remove(postId)) _liked.add(postId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kLiked, _liked.toList());
    notifyListeners();
    return _liked.contains(postId);
  }

  /// 切换收藏，返回切换后是否已收藏。
  /// 在线模式同样先乐观更新，失败回滚。
  Future<bool> toggleBookmark(String postId) async {
    if (ApiConfig.hasBackend) {
      if (!_loggedIn) {
        _actionError = '先登录再收藏';
        notifyListeners();
        return isBookmarked(postId);
      }
      final wasMarked = _bookmarked.contains(postId);
      final beforeCount = _bookmarks[postId];

      if (wasMarked) {
        _bookmarked.remove(postId);
      } else {
        _bookmarked.add(postId);
      }
      if (beforeCount != null) {
        _bookmarks[postId] = math.max(0, beforeCount + (wasMarked ? -1 : 1));
      }
      notifyListeners();

      try {
        final data = await ApiClient.instance.post('/api/posts/$postId/bookmark');
        final map = data is Map ? data : const {};
        final markedNow = map['bookmarked'] == true;
        if (markedNow) {
          _bookmarked.add(postId);
        } else {
          _bookmarked.remove(postId);
        }
        final count = (map['bookmarks'] as num?)?.toInt();
        if (count != null) _bookmarks[postId] = count;
        notifyListeners();
        return markedNow;
      } on ApiException catch (e) {
        if (wasMarked) {
          _bookmarked.add(postId);
        } else {
          _bookmarked.remove(postId);
        }
        if (beforeCount != null) _bookmarks[postId] = beforeCount;
        _lastError = e.message;
        _actionError = e.message;
        notifyListeners();
        return wasMarked;
      }
    }

    if (!_bookmarked.remove(postId)) _bookmarked.add(postId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kBookmarked, _bookmarked.toList());
    notifyListeners();
    return _bookmarked.contains(postId);
  }

  // —— 热度 ——

  /// 热度 = 点赞×3 + 收藏×2 + 评论×5
  int heatOf(String postId, int commentCount) {
    final index = _posts.indexWhere((p) => p.id == postId);
    if (index < 0) return 0;
    final post = _posts[index];
    return likesOf(post) * 3 + bookmarksOf(post) * 2 + commentCount * 5;
  }

  /// 按热度倒序
  List<Post> hotRank(int Function(String postId) commentCount) {
    final list = List<Post>.from(_posts);
    list.sort((a, b) => heatOf(b.id, commentCount(b.id))
        .compareTo(heatOf(a.id, commentCount(a.id))));
    return list;
  }

  Future<void> _persistUserPosts(SharedPreferences prefs) async {
    final userPosts = _posts.where((p) => !PostData.posts.contains(p)).toList();
    await prefs.setString(
      _kUserPosts,
      Uri.encodeComponent(jsonEncode(userPosts.map((e) => e.toJson()).toList())),
    );
  }

  List<Map<String, dynamic>> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = Uri.decodeComponent(raw);
      final list = jsonDecode(decoded) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }
}
