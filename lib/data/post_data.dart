import '../models/post.dart';

/// 社区帖子示例数据
class PostData {
  PostData._();

  static final List<Post> posts = [
    Post(
      id: 'post-001',
      authorName: 'Swiftie_13',
      authorAvatar: 'assets/avatars/avatar_1.png',
      time: '2 小时前',
      content: '每个 Era 都在讲同一个故事，已经循环一整天了，新专循环根本停不下来。',
      images: ['assets/posts/post_1.jpg'],
      tag: 'The Life of a Showgirl',
      likes: 326,
      comments: 48,
      bookmarks: 112,
    ),
    Post(
      id: 'post-002',
      authorName: 'Lover_Forever',
      authorAvatar: 'assets/avatars/avatar_2.png',
      time: '5 小时前',
      content: '演唱会现场太震撼了，灯光、舞台、每一首大合唱，每一幕都想再回放一次！',
      images: ['assets/posts/post_2.jpg'],
      tag: 'Eras Tour',
      likes: 1089,
      comments: 132,
      bookmarks: 267,
    ),
    Post(
      id: 'post-003',
      authorName: 'SpeakNow_1989',
      authorAvatar: 'assets/avatars/avatar_3.png',
      time: '昨天 22:10',
      content: '翻出旧碟机放 Red (Taylor’s Version)，All Too Well 十分钟版本听完还是会起鸡皮疙瘩。',
      images: ['assets/posts/post_3.jpg'],
      tag: 'Red (Taylor’s Version)',
      likes: 457,
      comments: 63,
      bookmarks: 198,
    ),
    Post(
      id: 'post-004',
      authorName: 'Folklore_Evermore',
      authorAvatar: 'assets/avatars/avatar_4.png',
      time: '昨天 18:42',
      content: 'folklore 和 evermore 连听一下午，窗外落雨的时候听这两张特别有叙事感，推荐给还没入坑民谣线的朋友。',
      images: ['assets/posts/post_4.jpg'],
      tag: 'folklore',
      likes: 284,
      comments: 31,
      bookmarks: 145,
    ),
  ];

  /// 按话题筛选
  static List<Post> byTag(String? tag) {
    if (tag == null || tag == '全部') return posts;
    return posts.where((p) => p.tag == tag).toList();
  }
}
