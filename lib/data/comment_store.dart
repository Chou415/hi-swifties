import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/comment.dart';
import 'api_client.dart';
import 'auth_api.dart';

/// 评论仓库：按帖子 id 分组，新评论置顶；支持楼中楼回复与点赞。
///
/// - 配置了后端：进入帖子详情时按需从 `/api/posts/:id/comments` 拉取，评论/点赞写回服务端
/// - 未配置后端：沿用 shared_preferences + 内置示例评论
class CommentStore extends ChangeNotifier {
  static const String _kComments = 'comments';
  static const String _kLiked = 'comment_liked_ids';

  final List<Comment> _comments = [];
  final Set<String> _liked = {};
  final Map<String, int> _likes = {};

  /// 各帖子的评论总数（列表页展示用，来自服务端）
  final Map<String, int> _totals = {};

  bool _remote = false;
  String? _lastError;

  List<Comment> get comments => List.unmodifiable(_comments);
  bool get isRemote => _remote;
  String? get lastError => _lastError;

  Future<void> load() async {
    if (ApiConfig.hasBackend) {
      // 在线模式按帖子懒加载，启动时不预取
      _remote = true;
      notifyListeners();
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    try {
      final saved = _decodeList(prefs.getString(_kComments));
      _comments
        ..clear()
        ..addAll(saved.map((e) => Comment.fromJson(e)));
    } catch (_) {
      _comments.clear();
    }
    _comments.addAll(_seedComments().where((c) => !_comments.any((s) => s.id == c.id)));
    _liked
      ..clear()
      ..addAll(prefs.getStringList(_kLiked) ?? const []);
    _remote = false;
    notifyListeners();
  }

  /// 帖子列表刷新后同步评论总数
  void applyCommentTotals(Map<String, int> totals) {
    if (totals.isEmpty) return;
    _totals.addAll(totals);
    notifyListeners();
  }

  /// 拉取某帖子的评论（在线模式；失败静默保留现有数据）
  Future<void> loadForPost(String postId) async {
    if (!ApiConfig.hasBackend) return;
    try {
      final data = await ApiClient.instance.get(
        '/api/posts/$postId/comments',
        query: {'limit': 50},
      );
      final items = (data is Map ? data['items'] as List? : null) ?? const [];

      _comments.removeWhere((c) => c.postId == postId);
      for (final raw in items) {
        final map = (raw as Map).cast<String, dynamic>();
        final comment = Comment.fromJson(map);
        _comments.add(comment);
        if (map['liked'] == true) _liked.add(comment.id);
        final likes = (map['likes'] as num?)?.toInt();
        if (likes != null) _likes[comment.id] = likes;
      }
      final total = (data is Map ? data['total'] as num? : null)?.toInt();
      _totals[postId] = total ?? _comments.where((c) => c.postId == postId).length;
      _remote = true;
      notifyListeners();
    } catch (e) {
      _lastError = '$e';
      debugPrint('[CommentStore] 拉取评论失败：$e');
    }
  }

  /// 某帖子下的一级评论（不含回复），新评论在前。
  List<Comment> rootComments(String postId) => _comments
      .where((c) => c.postId == postId && c.parentId == null)
      .toList();

  /// 某条一级评论下的回复。
  List<Comment> repliesOf(String parentId) =>
      _comments.where((c) => c.parentId == parentId).toList();

  int countForPost(String postId) {
    final total = _totals[postId];
    if (total != null) return total;
    return _comments.where((c) => c.postId == postId).length;
  }

  bool isLiked(String commentId) => _liked.contains(commentId);

  int likesOf(Comment comment) => _likes[comment.id] ??
      (comment.likes + (_remote ? 0 : (isLiked(comment.id) ? 1 : 0)));

  Future<Comment> addComment({
    required String postId,
    required String authorName,
    required String content,
    List<String> images = const [],
    String? parentId,
    String? replyTo,
  }) async {
    if (ApiConfig.hasBackend) {
      final data = await ApiClient.instance.post('/api/posts/$postId/comments', {
        'content': content,
        'images': images,
        'parentId': parentId,
        'replyTo': replyTo,
      });
      final map = (data as Map).cast<String, dynamic>();
      final comment = Comment.fromJson(map);
      _comments.insert(0, comment);
      _likes[comment.id] = (map['likes'] as num?)?.toInt() ?? 0;
      _totals[postId] = (_totals[postId] ?? 0) + 1;
      _remote = true;
      notifyListeners();
      return comment;
    }

    final prefs = await SharedPreferences.getInstance();
    final comment = Comment(
      id: 'comment-${DateTime.now().millisecondsSinceEpoch}',
      postId: postId,
      authorName: authorName,
      content: content,
      images: images,
      parentId: parentId,
      replyTo: replyTo,
      time: '刚刚',
      likes: 0,
    );
    _comments.insert(0, comment);
    _totals[postId] = (_totals[postId] ?? 0) + 1;
    await _persistComments(prefs);
    notifyListeners();
    return comment;
  }

  /// 切换评论点赞，返回切换后是否已赞。在线模式乐观更新，失败回滚。
  Future<bool> toggleLike(String commentId) async {
    if (ApiConfig.hasBackend) {
      final wasLiked = _liked.contains(commentId);
      final beforeCount = _likes[commentId];

      if (wasLiked) {
        _liked.remove(commentId);
      } else {
        _liked.add(commentId);
      }
      if (beforeCount != null) {
        _likes[commentId] = math.max(0, beforeCount + (wasLiked ? -1 : 1));
      }
      notifyListeners();

      try {
        final data = await ApiClient.instance.post('/api/comments/$commentId/like');
        final map = data is Map ? data : const {};
        final likedNow = map['liked'] == true;
        if (likedNow) {
          _liked.add(commentId);
        } else {
          _liked.remove(commentId);
        }
        final count = (map['likes'] as num?)?.toInt();
        if (count != null) _likes[commentId] = count;
        notifyListeners();
        return likedNow;
      } on ApiException catch (e) {
        if (wasLiked) {
          _liked.add(commentId);
        } else {
          _liked.remove(commentId);
        }
        if (beforeCount != null) _likes[commentId] = beforeCount;
        _lastError = e.message;
        notifyListeners();
        return wasLiked;
      }
    }

    if (!_liked.remove(commentId)) _liked.add(commentId);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_kLiked, _liked.toList());
    notifyListeners();
    return _liked.contains(commentId);
  }

  Future<void> _persistComments(SharedPreferences prefs) async {
    final local = _comments.where((c) => !c.id.startsWith('seed-')).toList();
    await prefs.setString(
      _kComments,
      Uri.encodeComponent(jsonEncode(local.map((e) => e.toJson()).toList())),
    );
  }

  List<Comment> _seedComments() => const [
        Comment(
          id: 'seed-c001',
          postId: 'post-001',
          authorName: 'Lover_Forever',
          content: '循环到现在还是出不来，每张 Era 的情绪衔接真的很妙。',
          time: '1 小时前',
          likes: 12,
        ),
        Comment(
          id: 'seed-c002',
          postId: 'post-001',
          authorName: 'SpeakNow_1989',
          content: '同一张专辑反复听，歌词细节每次都能挖到新东西。',
          time: '40 分钟前',
          likes: 6,
        ),
        Comment(
          id: 'seed-c003',
          postId: 'post-002',
          authorName: 'Folklore_Evermore',
          content: '现场大合唱那段录音我一直存在手机里，随时想回看。',
          time: '3 小时前',
          likes: 9,
        ),
      ];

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
