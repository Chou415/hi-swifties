/// 视频类型，同时作为视频话题标签。
enum VideoType { mv, live, interview, documentary, stage }

extension VideoTypeX on VideoType {
  String get label {
    switch (this) {
      case VideoType.mv:
        return '官方MV';
      case VideoType.live:
        return '巡演现场';
      case VideoType.interview:
        return '访谈';
      case VideoType.documentary:
        return '幕后纪录';
      case VideoType.stage:
        return '颁奖舞台';
    }
  }

  /// 话题标签（带 # 号）
  String get topicTag => '#$label';

  static VideoType fromName(String? name, [VideoType fallback = VideoType.mv]) {
    return VideoType.values.firstWhere(
      (e) => e.name == name,
      orElse: () => fallback,
    );
  }
}

/// 视频条目：MV / 现场 / 访谈 / 纪录等，封面 + 外链播放。
class VideoItem {
  final String id;
  final String title;
  final String description;
  final VideoType type;
  final String coverAsset;
  final String url;
  final String duration;
  final String date;
  final String source;

  const VideoItem({
    required this.id,
    required this.title,
    required this.description,
    required this.type,
    required this.coverAsset,
    required this.url,
    required this.duration,
    required this.date,
    required this.source,
  });

  /// 话题标签（不含 # 号，与社区话题口径一致）
  String get topic => type.label;

  /// 话题标签（带 # 号）
  String get topicTag => type.topicTag;

  /// 是否为本机用户投稿（内置条目 id 以 vid- 开头，投稿以 vid-user- 开头）
  bool get isUserPosted => id.startsWith('vid-user-');

  factory VideoItem.fromJson(Map<String, dynamic> json) => VideoItem(
        id: json['id'] as String,
        title: json['title'] as String,
        description: json['description'] as String? ?? '',
        type: VideoTypeX.fromName(json['type'] as String?),
        coverAsset: json['coverAsset'] as String? ?? '',
        url: json['url'] as String? ?? '',
        duration: json['duration'] as String? ?? '--:--',
        date: json['date'] as String? ?? '',
        source: json['source'] as String? ?? '粉丝投稿',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'type': type.name,
        'coverAsset': coverAsset,
        'url': url,
        'duration': duration,
        'date': date,
        'source': source,
      };
}
