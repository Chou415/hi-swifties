import '../models/news_item.dart';

/// 资讯条目示例数据
class NewsData {
  NewsData._();

  static final List<NewsItem> items = [
    NewsItem(
      id: 'news-006',
      title: '《Patient Zero》登顶 Hot AC 电台周榜，Hot 100 位列第 12',
      summary:
          '电台榜（MediaBase 口径，统计周 11/15–21，约 4,951 次播放）由第 4 升至第 1；Billboard Hot 100（11/28 期）第 12 位，上周第 10，在榜第 8 周，峰值第 1。两套榜单口径不同，分开标注。',
      source: 'Hi, Swifties 编辑部',
      date: '2026-11-28',
      coverAsset: 'assets/news/news_6.jpg',
      category: NewsCategory.chart,
      isLatest: true,
    ),
    NewsItem(
      id: 'news-001',
      title: 'Taylor Swift 全新专辑《The Tortured Poets Department》正式上线',
      summary: '新专收录 Fortnight 等曲目，文学化表达延续上一张创作脉络，乐评与榜单表现持续更新。',
      source: 'Hi, Swifties 编辑部',
      date: '2024-04-19',
      coverAsset: 'assets/news/news_1.jpg',
      category: NewsCategory.newAlbum,
    ),
    NewsItem(
      id: 'news-002',
      title: 'Taylor Swift 再度登上 Billboard 榜单，多首作品同时在榜',
      summary: '重录版与原版作品共同进入榜单区间，流媒体播放量持续走高，完整榜单成绩可在详情页查看。',
      source: 'Billboard 编译',
      date: '2024-05-02',
      coverAsset: 'assets/news/news_2.jpg',
      category: NewsCategory.chart,
    ),
    NewsItem(
      id: 'news-003',
      title: 'The Eras Tour 巡演场次与开售日程汇总',
      summary: '各站巡演时间、票务开售节点与观演提示持续更新，粉丝可在收藏页标记关注场次。',
      source: '巡演公告整理',
      date: '2024-05-10',
      coverAsset: 'assets/news/news_3.jpg',
      category: NewsCategory.tour,
    ),
    NewsItem(
      id: 'news-004',
      title: '外电快讯：外媒解读 Taylor 新专创作脉络与制作阵容',
      summary: '海外媒体围绕专辑叙事、合作制作人与编曲细节进行评述，本站提供中文摘要翻译。',
      source: '外电编译',
      date: '2024-05-15',
      coverAsset: 'assets/news/news_4.jpg',
      category: NewsCategory.foreignPress,
    ),
    NewsItem(
      id: 'news-005',
      title: 'Red (Taylor’s Version) 十分钟版 All Too Well 幕后回顾',
      summary: '重录专辑储备曲与加长版本的创作背景，回顾 Red 时期的叙事线索与现场演绎。',
      source: 'Hi, Swifties 编辑部',
      date: '2024-05-20',
      coverAsset: 'assets/news/news_5.jpg',
      category: NewsCategory.newAlbum,
    ),
  ];

  /// 按分类筛选
  static List<NewsItem> byCategory(NewsCategory? category) {
    if (category == null) return items;
    return items.where((n) => n.category == category).toList();
  }
}
