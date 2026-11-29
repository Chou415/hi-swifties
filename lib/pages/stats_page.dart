import 'package:flutter/material.dart';

import '../data/favorite_store.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 流量数据：浏览统计 + 最近 7 天走势
class StatsPage extends StatelessWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final user = provider.user;
    final favorites = (provider.store as FavoriteStore).favorites.length;
    final posts = provider.posts.posts.length;
    final news = provider.news.items.length;
    final week = user.weekViews;
    final maxCount = week.fold<int>(1, (m, e) => e.value > m ? e.value : m);

    return Scaffold(
      appBar: AppBar(title: const Text('流量数据')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          Row(
            children: [
              _StatCard(label: '累计浏览', value: '${user.totalViews}'),
              const SizedBox(width: AppSpacing.gapSmall),
              _StatCard(label: '今日浏览', value: '${user.todayViews}'),
            ],
          ),
          const SizedBox(height: AppSpacing.gapSmall),
          Row(
            children: [
              _StatCard(label: '收藏专辑', value: '$favorites'),
              const SizedBox(width: AppSpacing.gapSmall),
              _StatCard(label: '社区帖子', value: '$posts'),
              const SizedBox(width: AppSpacing.gapSmall),
              _StatCard(label: '资讯条目', value: '$news'),
            ],
          ),
          const SizedBox(height: AppSpacing.gapCard),
          Text('最近 7 天浏览', style: AppTextStyles.titleCardStyle(context)),
          const SizedBox(height: AppSpacing.gapSmall),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: Column(
              children: [
                SizedBox(
                  height: 140,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (final e in week)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Text(
                                  '${e.value}',
                                  style: AppTextStyles.captionStyle(context),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  height: e.value == 0
                                      ? 3
                                      : (e.value / maxCount) * 100,
                                  decoration: BoxDecoration(
                                    color: e.value == 0
                                        ? Theme.of(context)
                                            .colorScheme
                                            .primaryContainer
                                        : Theme.of(context).colorScheme.primary,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(6),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final e in week)
                      Expanded(
                        child: Center(
                          child: Text(
                            e.key,
                            style: AppTextStyles.captionStyle(context),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Container(
            padding: const EdgeInsets.all(AppSpacing.paddingCard),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            ),
            child: Text(
              '流量数据只统计本机 App 内的浏览行为，用来看看自己最近翻了多少张专辑。打开专辑详情会被记一次浏览。',
              style: AppTextStyles.captionStyle(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;

  const _StatCard({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          boxShadow: AppSpacing.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(height: 2),
            Text(label, style: AppTextStyles.captionStyle(context)),
          ],
        ),
      ),
    );
  }
}

