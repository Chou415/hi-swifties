import '../utils/time_text.dart';

/// 社区帖子模型
class Post {
  final String id;
  final String authorId; // 作者账号标识（未接后端时为空，按昵称匹配）
  final String authorName; // 昵称
  final String authorAvatar; // 头像资源路径
  final String time; // 发布时间（展示文案）
  final String content; // 正文
  final List<String> images; // 配图资源路径
  final String? tag; // 话题标签（专辑 / 巡演 / 歌曲）
  /// 版式：auto 自适应 / wide 横版大图 / tall 竖版长图
  final String layout;
  final int likes; // 点赞数
  final int comments; // 评论数
  final int bookmarks; // 收藏数
  final DateTime? createdAt; // 真实发布时间，用来算相对时间

  const Post({
    required this.id,
    this.authorId = '',
    required this.authorName,
    required this.authorAvatar,
    required this.time,
    required this.content,
    required this.images,
    this.tag,
    this.layout = 'auto',
    required this.likes,
    required this.comments,
    required this.bookmarks,
    this.createdAt,
  });

  /// 展示用发布时间：优先按 createdAt 算，老数据退回原本文案
  String get timeText => relativeTime(createdAt, fallback: time);

  factory Post.fromJson(Map<String, dynamic> json) => Post(
        id: json['id'] as String,
        authorId: json['authorId']?.toString() ?? '',
        authorName: json['authorName'] as String,
        authorAvatar: json['authorAvatar'] as String,
        time: json['time']?.toString() ?? '',
        content: json['content'] as String,
        images: (json['images'] as List<dynamic>).cast<String>(),
        tag: json['tag'] as String?,
        layout: (json['layout'] as String?) ?? 'auto',
        likes: json['likes'] as int,
        comments: json['comments'] as int,
        bookmarks: json['bookmarks'] as int,
        createdAt: parseTime(json['createdAt']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'authorName': authorName,
        'authorAvatar': authorAvatar,
        'time': time,
        'content': content,
        'images': images,
        'tag': tag,
        'layout': layout,
        'likes': likes,
        'comments': comments,
        'bookmarks': bookmarks,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
      };
}
