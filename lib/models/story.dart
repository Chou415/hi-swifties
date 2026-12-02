import '../utils/time_text.dart';

/// 用户故事（Story）：一条图 + 一句话，24 小时后自动过期。
class Story {
  final String id;
  final String userId;
  final String userName;
  final String avatar;
  final String mediaUrl;
  final String text;
  final DateTime? createdAt;
  final DateTime? expiresAt;

  const Story({
    required this.id,
    required this.userId,
    required this.userName,
    required this.avatar,
    required this.mediaUrl,
    required this.text,
    this.createdAt,
    this.expiresAt,
  });

  bool get active {
    final e = expiresAt;
    if (e == null) return true;
    return DateTime.now().isBefore(e);
  }

  String get timeText => relativeTime(createdAt, fallback: '刚刚');

  factory Story.fromJson(Map<String, dynamic> json) => Story(
        id: json['id']?.toString() ?? '',
        userId: json['userId']?.toString() ?? '',
        userName: json['userName']?.toString() ?? 'Swiftie',
        avatar: json['avatar']?.toString() ?? '',
        mediaUrl: json['mediaUrl']?.toString() ?? '',
        text: json['text']?.toString() ?? '',
        createdAt: parseTime(json['createdAt']),
        expiresAt: parseTime(json['expiresAt']),
      );
}

/// 同一个人的多条故事打包成一组，首页一个圆圈。
class StoryGroup {
  final String userId;
  final String userName;
  final String avatar;
  final List<Story> stories;

  const StoryGroup({
    required this.userId,
    required this.userName,
    required this.avatar,
    required this.stories,
  });

  Story get latest => stories.first;
}
