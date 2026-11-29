import '../models/video_item.dart';

/// 视频馆内置示例数据与播放链接工具。
///
/// 播放链接走外链（B站搜索结果），与单曲详情跳转网易云同一套思路：
/// 本机不托管视频文件，点击后由系统浏览器 / B站 App 打开。
/// 用户投稿由 `VideoStore` 在本机持久化，合并到列表最前面。
class VideoData {
  VideoData._();

  static String _searchUrl(String keyword) =>
      'https://search.bilibili.com/all?keyword=${Uri.encodeComponent('Taylor Swift $keyword')}';

  static const List<VideoItem> items = [
    VideoItem(
      id: 'vid-love-story',
      title: 'Love Story 官方 MV',
      description: 'Fearless 时期代表作，古堡长裙与纯白婚礼意象的早期经典 MV。',
      type: VideoType.mv,
      coverAsset: 'assets/covers/fearless.jpg',
      url: '',
      duration: '4:17',
      date: '2008',
      source: 'Big Machine',
    ),
    VideoItem(
      id: 'vid-ybwm',
      title: 'You Belong With Me 官方 MV',
      description: '校园冤家叙事，荣获 MTV 最佳女歌手录影带，青春喜剧感拉满。',
      type: VideoType.mv,
      coverAsset: 'assets/covers/fearless_tv.jpg',
      url: '',
      duration: '4:07',
      date: '2009',
      source: 'Big Machine',
    ),
    VideoItem(
      id: 'vid-lwymmd',
      title: 'Look What You Made Me Do 官方 MV',
      description: 'Reputation 时期开篇之作，蛇与旧我意象密集，暗黑反转收尾。',
      type: VideoType.mv,
      coverAsset: 'assets/covers/reputation.jpg',
      url: '',
      duration: '4:19',
      date: '2017',
      source: 'Big Machine',
    ),
    VideoItem(
      id: 'vid-cardigan',
      title: 'cardigan 官方 MV',
      description: 'Folklore 长发屋与悬崖阶梯，冷调水彩质感的私密叙事影像。',
      type: VideoType.mv,
      coverAsset: 'assets/covers/folklore.jpg',
      url: '',
      duration: '3:54',
      date: '2020',
      source: 'Republic',
    ),
    VideoItem(
      id: 'vid-atw',
      title: 'All Too Well (10 分钟版) 短片',
      description: 'Red (Taylor’s Version) 配套短片，含独立叙事与演员演绎的长篇影像。',
      type: VideoType.documentary,
      coverAsset: 'assets/covers/red_tv.jpg',
      url: '',
      duration: '14:37',
      date: '2021',
      source: 'Republic',
    ),
    VideoItem(
      id: 'vid-eras-live',
      title: 'The Eras Tour 现场高光',
      description: '巡演多时代串烧现场剪辑，换装、舞美与全场大合唱名场面合集。',
      type: VideoType.live,
      coverAsset: 'assets/banners/eras_collage.jpg',
      url: '',
      duration: '10:24',
      date: '2023',
      source: '现场剪辑',
    ),
    VideoItem(
      id: 'vid-long-pond',
      title: 'Folklore: The Long Pond Studio 现场',
      description: '长湖屋录音室不插电现场，乐队围炉演绎 Folklore 整张专辑。',
      type: VideoType.live,
      coverAsset: 'assets/covers/evermore.jpg',
      url: '',
      duration: '1:05:12',
      date: '2020',
      source: 'Disney+',
    ),
    VideoItem(
      id: 'vid-interview',
      title: '新专创作访谈',
      description: '聊写歌动机、专辑概念与幕后灵感，谈版本重录的心路历程。',
      type: VideoType.interview,
      coverAsset: 'assets/covers/lover.jpg',
      url: '',
      duration: '18:42',
      date: '2019',
      source: '电台访谈',
    ),
    VideoItem(
      id: 'vid-2026-mix',
      title: '出道 20 周年回顾混剪',
      description: '2006–2026 二十个时代串联，从乡村少女到舞台女王的影像混剪。',
      type: VideoType.stage,
      coverAsset: 'assets/covers/showgirl.jpg',
      url: '',
      duration: '6:30',
      date: '2026',
      source: '粉丝剪辑',
    ),
  ];

  /// 播放链接：优先显式 url，否则按标题拼 B 站搜索。
  static String playUrl(VideoItem item) =>
      item.url.trim().isNotEmpty ? item.url : _searchUrl(item.title);
}
