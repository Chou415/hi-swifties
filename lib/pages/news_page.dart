import 'package:flutter/material.dart';

import '../main.dart';
import '../models/news_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'compose_news_page.dart';
import 'news_detail_page.dart';

/// 资讯页面：内置资讯 + 用户自定义上传
class NewsPage extends StatefulWidget {
  const NewsPage({super.key});

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  NewsCategory? _category;

  Future<void> _openCompose() async {
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ComposeNewsPage()),
    );
    if (added == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final news = ListenableProvider.of(context).news;
    final list = news.byCategory(_category);

    return Scaffold(
      appBar: AppBar(title: const Text('资讯')),
      body: Column(
        children: [
          // 分类标签栏
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.paddingPage),
              children: [
                _CategoryChip(
                  label: '全部',
                  active: _category == null,
                  onTap: () => setState(() => _category = null),
                ),
                ...NewsCategory.values.map((c) => _CategoryChip(
                      label: c.label,
                      active: _category == c,
                      onTap: () => setState(() => _category = c),
                    )),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text('这个分类还没有资讯', style: AppTextStyles.captionStyle(context)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.paddingPage),
                    itemCount: list.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.gapCard),
                    itemBuilder: (context, i) => _NewsCard(
                      item: list[i],
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => NewsDetailPage(item: list[i]),
                        ),
                      ),
                      onLongPress: list[i].isUser
                          ? () => _confirmDelete(list[i].id)
                          : null,
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCompose,
        backgroundColor: AppColors.primary,
        icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 20),
        label: const Text('发布资讯', style: TextStyle(color: Colors.white)),
      ),
    );
  }

  Future<void> _confirmDelete(String id) async {
    final news = ListenableProvider.of(context).news;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除资讯'),
        content: const Text('删除后不可恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await news.removeNews(id);
      if (mounted) setState(() {});
    }
  }
}

class _CategoryChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _CategoryChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.gapSmall),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => onTap(),
        backgroundColor: Theme.of(context).cardTheme.color,
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(
          color: active
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).colorScheme.onSurface,
        ),
        side: BorderSide.none,
      ),
    );
  }
}

class _NewsCard extends StatelessWidget {
  final NewsItem item;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  const _NewsCard({required this.item, required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.paddingCard),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          boxShadow: AppSpacing.cardShadow,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppImage(
              path: item.coverAsset,
              width: 84,
              height: 84,
              radius: AppSpacing.radiusImage,
            ),
            const SizedBox(width: AppSpacing.gapSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.title,
                          style: AppTextStyles.titleCardStyle(context),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (item.isLatest)
                        Container(
                          margin: const EdgeInsets.only(left: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                          ),
                          child: Text(
                            item.isUser ? '我的' : '最新',
                            style: TextStyle(
                              fontSize: 10,
                              color: Theme.of(context).colorScheme.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.summary,
                    style: AppTextStyles.bodyStyle(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${item.source} · ${item.date}',
                    style: AppTextStyles.captionStyle(context),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.outline),
          ],
        ),
      ),
    );
  }
}
