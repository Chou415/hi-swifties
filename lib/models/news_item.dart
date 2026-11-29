/// 资讯分类
enum NewsCategory { newAlbum, chart, tour, foreignPress }

extension NewsCategoryX on NewsCategory {
  String get label {
    switch (this) {
      case NewsCategory.newAlbum:
        return '新专动态';
      case NewsCategory.chart:
        return '榜单奖项';
      case NewsCategory.tour:
        return '巡演日程';
      case NewsCategory.foreignPress:
        return '外电快讯';
    }
  }
}

/// 资讯条目模型：既承载内置资讯，也承载用户本地发布的资讯。
class NewsItem {
  final String id;
  final String title; // 标题
  final String summary; // 摘要
  final String source; // 来源 / 作者
  final String date; // 日期
  final String coverAsset; // 缩略图资源路径（asset 或本地文件）
  final NewsCategory category;
  final bool isLatest; // 是否最新标记
  final String? detailUrl; // 详情外链
  final String content; // 正文
  final bool isUser; // 是否用户自定义上传

  const NewsItem({
    required this.id,
    required this.title,
    required this.summary,
    required this.source,
    required this.date,
    required this.coverAsset,
    required this.category,
    this.isLatest = false,
    this.detailUrl,
    this.content = '',
    this.isUser = false,
  });

  factory NewsItem.fromJson(Map<String, dynamic> json) => NewsItem(
        id: json['id'] as String,
        title: json['title'] as String,
        summary: json['summary'] as String? ?? '',
        source: json['source'] as String? ?? '本机用户',
        date: json['date'] as String? ?? '',
        coverAsset: json['coverAsset'] as String? ?? '',
        category: NewsCategory.values[(json['category'] as int?) ?? 0],
        isLatest: json['isLatest'] as bool? ?? false,
        detailUrl: json['detailUrl'] as String?,
        content: json['content'] as String? ?? '',
        isUser: json['isUser'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'summary': summary,
        'source': source,
        'date': date,
        'coverAsset': coverAsset,
        'category': category.index,
        'isLatest': isLatest,
        'detailUrl': detailUrl,
        'content': content,
        'isUser': isUser,
      };

  /// 详情页正文：没有单独正文时回落为摘要
  String get body => content.trim().isEmpty ? summary : content;
}
