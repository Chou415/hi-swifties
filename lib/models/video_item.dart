/// 视频类型，同时作为视频话题标签。
enum VideoType { mv, live, interview, documentary, stage, fan, vlog }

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
      case VideoType.fan:
        return '饭拍';
      case VideoType.vlog:
        return '粉丝日常';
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

/// 文字水印位置
enum WatermarkPosition { topLeft, topRight, bottomLeft, bottomRight, center }

extension WatermarkPositionX on WatermarkPosition {
  String get label {
    switch (this) {
      case WatermarkPosition.topLeft:
        return '左上';
      case WatermarkPosition.topRight:
        return '右上';
      case WatermarkPosition.bottomLeft:
        return '左下';
      case WatermarkPosition.bottomRight:
        return '右下';
      case WatermarkPosition.center:
        return '居中';
    }
  }

  static WatermarkPosition fromName(String? name) =>
      WatermarkPosition.values.firstWhere(
        (e) => e.name == name,
        orElse: () => WatermarkPosition.bottomLeft,
      );
}

/// 一条字幕：出现时间段 + 文本
class VideoSubtitle {
  final double start; // 秒
  final double end; // 秒
  final String text;

  const VideoSubtitle({
    required this.start,
    required this.end,
    required this.text,
  });

  bool visibleAt(double seconds) => seconds >= start && seconds <= end;

  String get range => '${_fmt(start)} - ${_fmt(end)}';

  static String _fmt(double s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).floor().toString().padLeft(2, '0');
    return '$m:$sec';
  }

  factory VideoSubtitle.fromJson(Map<String, dynamic> json) => VideoSubtitle(
        start: (json['start'] as num?)?.toDouble() ?? 0,
        end: (json['end'] as num?)?.toDouble() ?? 0,
        text: json['text'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {'start': start, 'end': end, 'text': text};
}

/// 视频条目：社区 Feed 与沉浸流共用。
///
/// 既承载外链视频（B站 / YouTube），也承载用户投稿的本地视频；
/// 投稿时会带上水印、字幕与拍摄参数，进入沉浸流后按这些参数渲染。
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

  // —— 作者信息 ——
  final String authorId;
  final String authorName;
  final String authorAvatar;

  // —— 互动数据 ——
  final int likes;
  final int plays;
  final int commentCount;
  /// 是否已被当前用户点赞（由本地/服务端回填）
  final bool liked;
  final bool bookmarked;

  // —— 编辑参数（投稿前设置） ——
  /// 画幅比例：'9:16' 竖屏 / '16:9' 横屏 / '1:1'
  final String ratio;
  /// 画质档位：'720p' / '1080p' / '2K' / '4K'
  final String quality;
  /// 倍速
  final double speed;

  // —— 文字水印 ——
  final String watermarkText;
  final WatermarkPosition watermarkPosition;
  final double watermarkOpacity; // 0.1 ~ 1.0
  final double watermarkSize; // 12 ~ 28

  // —— 字幕 ——
  final List<VideoSubtitle> subtitles;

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
    this.authorId = '',
    this.authorName = 'Swifties',
    this.authorAvatar = '',
    this.likes = 0,
    this.plays = 0,
    this.commentCount = 0,
    this.liked = false,
    this.bookmarked = false,
    this.ratio = '9:16',
    this.quality = '1080p',
    this.speed = 1.0,
    this.watermarkText = '',
    this.watermarkPosition = WatermarkPosition.bottomLeft,
    this.watermarkOpacity = 0.65,
    this.watermarkSize = 14,
    this.subtitles = const [],
  });

  /// 话题标签（不含 # 号，与社区话题口径一致）
  String get topic => type.label;

  /// 话题标签（带 # 号）
  String get topicTag => type.topicTag;

  /// 是否为本机用户投稿（内置条目 id 以 vid- 开头，投稿以 vid-user- 开头）
  bool get isUserPosted => id.startsWith('vid-user-');

  /// 画幅宽高比：兼容 '9:16' / '16:9' / '1:1' 与任意 'W:H'（如 '1080:1920'）
  double get aspectRatio {
    final m = RegExp(r'^\s*(\d+(?:\.\d+)?)\s*[:x×]\s*(\d+(?:\.\d+)?)\s*$')
        .firstMatch(ratio);
    if (m != null) {
      final w = double.tryParse(m.group(1)!) ?? 0;
      final h = double.tryParse(m.group(2)!) ?? 0;
      if (w > 0 && h > 0) return w / h;
    }
    switch (ratio) {
      case '16:9':
        return 16 / 9;
      case '1:1':
        return 1;
      default:
        return 9 / 16;
    }
  }

  bool get isPortrait => aspectRatio < 1;

  /// 横屏或方形：沉浸流里用「模糊背景 + 完整画面」，竖屏才铺满裁剪
  bool get isWideFrame => aspectRatio >= 0.85;

  /// 播放量展示：1.2万 / 3.4亿
  String get playsText {
    if (plays >= 100000000) return '${(plays / 100000000).toStringAsFixed(1)}亿';
    if (plays >= 10000) return '${(plays / 10000).toStringAsFixed(1)}万';
    return '$plays';
  }

  VideoItem copyWith({
    int? likes,
    int? plays,
    int? commentCount,
    bool? liked,
    bool? bookmarked,
  }) =>
      VideoItem(
        id: id,
        title: title,
        description: description,
        type: type,
        coverAsset: coverAsset,
        url: url,
        duration: duration,
        date: date,
        source: source,
        authorId: authorId,
        authorName: authorName,
        authorAvatar: authorAvatar,
        likes: likes ?? this.likes,
        plays: plays ?? this.plays,
        commentCount: commentCount ?? this.commentCount,
        liked: liked ?? this.liked,
        bookmarked: bookmarked ?? this.bookmarked,
        ratio: ratio,
        quality: quality,
        speed: speed,
        watermarkText: watermarkText,
        watermarkPosition: watermarkPosition,
        watermarkOpacity: watermarkOpacity,
        watermarkSize: watermarkSize,
        subtitles: subtitles,
      );

  factory VideoItem.fromJson(Map<String, dynamic> json) => VideoItem(
        id: json['id'] as String,
        title: json['title'] as String? ?? '',
        description: json['description'] as String? ?? '',
        type: VideoTypeX.fromName(json['type'] as String?),
        coverAsset: json['coverAsset'] as String? ?? '',
        url: json['url'] as String? ?? '',
        duration: json['duration'] as String? ?? '--:--',
        date: json['date'] as String? ?? '',
        source: json['source'] as String? ?? '粉丝投稿',
        authorId: json['authorId'] as String? ?? '',
        authorName: json['authorName'] as String? ?? 'Swifties',
        authorAvatar: json['authorAvatar'] as String? ?? '',
        likes: (json['likes'] as num?)?.toInt() ?? 0,
        plays: (json['plays'] as num?)?.toInt() ?? 0,
        commentCount: (json['commentCount'] as num?)?.toInt() ?? 0,
        liked: json['liked'] as bool? ?? false,
        bookmarked: json['bookmarked'] as bool? ?? false,
        ratio: json['ratio'] as String? ?? '9:16',
        quality: json['quality'] as String? ?? '1080p',
        speed: (json['speed'] as num?)?.toDouble() ?? 1.0,
        watermarkText: json['watermarkText'] as String? ?? '',
        watermarkPosition:
            WatermarkPositionX.fromName(json['watermarkPosition'] as String?),
        watermarkOpacity:
            (json['watermarkOpacity'] as num?)?.toDouble() ?? 0.65,
        watermarkSize: (json['watermarkSize'] as num?)?.toDouble() ?? 14,
        subtitles: (json['subtitles'] as List?)
                ?.map((e) =>
                    VideoSubtitle.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            const [],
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
        'authorId': authorId,
        'authorName': authorName,
        'authorAvatar': authorAvatar,
        'likes': likes,
        'plays': plays,
        'commentCount': commentCount,
        'liked': liked,
        'bookmarked': bookmarked,
        'ratio': ratio,
        'quality': quality,
        'speed': speed,
        'watermarkText': watermarkText,
        'watermarkPosition': watermarkPosition.name,
        'watermarkOpacity': watermarkOpacity,
        'watermarkSize': watermarkSize,
        'subtitles': subtitles.map((e) => e.toJson()).toList(),
      };
}
