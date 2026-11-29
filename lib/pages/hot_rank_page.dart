import 'package:flutter/material.dart';

import '../main.dart';
import '../models/post.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'post_detail_page.dart';

/// 帖子热度榜：点赞×3 + 收藏×2 + 评论×5
class HotRankPage extends StatelessWidget {
  const HotRankPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final ranked = provider.posts
        .hotRank((id) => provider.comments.countForPost(id));

    return Scaffold(
      appBar: AppBar(title: const Text('热度榜')),
      body: ListView.separated(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        itemCount: ranked.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.gapSmall),
        itemBuilder: (context, i) {
          final post = ranked[i];
          final comments = provider.comments.countForPost(post.id);
          final heat = provider.posts.heatOf(post.id, comments);
          return _RankTile(
            index: i + 1,
            post: post,
            heat: heat,
            comments: comments,
            likes: provider.posts.likesOf(post),
            bookmarks: provider.posts.bookmarksOf(post),
          );
        },
      ),
    );
  }
}

class _RankTile extends StatelessWidget {
  final int index;
  final Post post;
  final int heat;
  final int comments;
  final int likes;
  final int bookmarks;

  const _RankTile({
    required this.index,
    required this.post,
    required this.heat,
    required this.comments,
    required this.likes,
    required this.bookmarks,
  });

  @override
  Widget build(BuildContext context) {
    final top3 = index <= 3;
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
      ),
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
            Container(
              width: 30,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: top3
                    ? AppColors.primary
                    : Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$index',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: top3
                      ? Theme.of(context).colorScheme.onPrimary
                      : Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.gapSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.content,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyStyle(context),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        post.authorName,
                        style: AppTextStyles.captionStyle(context),
                      ),
                      const SizedBox(width: 8),
                      if (post.tag != null)
                        Text(
                          '#${post.tag}',
                          style: AppTextStyles.captionStyle(context),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _mini(context, Icons.local_fire_department, '$heat', AppColors.primary),
                      const SizedBox(width: 10),
                      _mini(context, Icons.favorite_border, '$likes', null),
                      const SizedBox(width: 10),
                      _mini(context, Icons.chat_bubble_outline, '$comments', null),
                      const SizedBox(width: 10),
                      _mini(context, Icons.bookmark_border, '$bookmarks', null),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _mini(BuildContext context, IconData icon, String text, Color? color) {
    return Row(
      children: [
        Icon(
          icon,
          size: 15,
          color: color ?? Theme.of(context).colorScheme.outline,
        ),
        const SizedBox(width: 3),
        Text(text, style: AppTextStyles.captionStyle(context)),
      ],
    );
  }
}
