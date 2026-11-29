/// 评论模型：归属某个帖子，记录作者昵称、正文、配图、回复关系、展示时间与点赞数。
class Comment {
  final String id;
  final String postId;
  final String authorName;
  final String content;
  final List<String> images; // 评论配图（本地文件路径）
  final String? parentId; // 楼中楼：被回复的评论 id
  final String? replyTo; // 被回复的作者昵称
  final String time; // 发布时间展示文案
  final int likes;

  const Comment({
    required this.id,
    required this.postId,
    required this.authorName,
    required this.content,
    this.images = const [],
    this.parentId,
    this.replyTo,
    required this.time,
    required this.likes,
  });

  factory Comment.fromJson(Map<String, dynamic> json) => Comment(
        id: json['id'] as String,
        postId: json['postId'] as String,
        authorName: json['authorName'] as String,
        content: json['content'] as String,
        images: (json['images'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            const [],
        parentId: json['parentId'] as String?,
        replyTo: json['replyTo'] as String?,
        time: json['time'] as String,
        likes: json['likes'] as int,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'postId': postId,
        'authorName': authorName,
        'content': content,
        'images': images,
        'parentId': parentId,
        'replyTo': replyTo,
        'time': time,
        'likes': likes,
      };
}
