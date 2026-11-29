import 'package:flutter/material.dart';

import '../data/topic_utils.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 话题榜：按帖子热度排序，点击话题回到社区查看相关内容
class TopicBoardPage extends StatelessWidget {
  final List<TopicStat> topics;

  const TopicBoardPage({super.key, required this.topics});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('话题榜')),
      body: topics.isEmpty
          ? Center(
              child: Text(
                '还没有话题，去社区发一条带 #话题 的帖子吧',
                style: AppTextStyles.bodyStyle(context),
                textAlign: TextAlign.center,
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.paddingPage),
              itemCount: topics.length,
              separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.gapSmall),
              itemBuilder: (context, i) {
                final t = topics[i];
                final top3 = i < 3;
                return InkWell(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  onTap: () => Navigator.of(context).pop(t.topic),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.paddingCard,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardTheme.color,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                      boxShadow: AppSpacing.cardShadow,
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: top3 ? 18 : 15,
                              fontWeight: FontWeight.bold,
                              color: top3 ? AppColors.primary : AppColors.textHint,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            t.tag,
                            style: AppTextStyles.titleCardStyle(context),
                          ),
                        ),
                        Text(
                          '${t.count} 帖',
                          style: AppTextStyles.captionStyle(context),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.chevron_right,
                          size: 18,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
