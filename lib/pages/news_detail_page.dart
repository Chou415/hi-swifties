import 'package:flutter/material.dart';

import '../models/news_item.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 资讯详情页
class NewsDetailPage extends StatelessWidget {
  final NewsItem item;

  const NewsDetailPage({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final paragraphs =
        item.body.split('\n').where((e) => e.trim().isNotEmpty).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('资讯详情')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          AppImage(
            path: item.coverAsset,
            width: double.infinity,
            height: 200,
            radius: AppSpacing.radiusCard,
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Text(item.title, style: AppTextStyles.titleLargeStyle(context)),
          const SizedBox(height: AppSpacing.gapSmall),
          Row(
            children: [
              if (item.isLatest)
                Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                  ),
                  child: const Text(
                    '最新',
                    style: TextStyle(fontSize: 10, color: Colors.white),
                  ),
                ),
              Text(
                '${item.category.label} · ${item.source} · ${item.date}',
                style: AppTextStyles.captionStyle(context),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          const Divider(height: 1),
          const SizedBox(height: AppSpacing.gapMedium),
          for (final p in paragraphs)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.gapSmall),
              child: Text(
                p,
                style: AppTextStyles.bodyStyle(context).copyWith(height: 1.7),
              ),
            ),
          if (item.detailUrl != null) ...[
            const SizedBox(height: AppSpacing.gapMedium),
            OutlinedButton.icon(
              onPressed: () => NativeBridge.openUrl(item.detailUrl!),
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('查看原文'),
            ),
          ],
          const SizedBox(height: AppSpacing.gapMedium),
        ],
      ),
    );
  }
}
