import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/follow_store.dart';
import '../main.dart';
import '../models/post.dart';
import '../models/video_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import '../widgets/ui_kit.dart';
import '../widgets/video_card.dart';
import 'post_detail_page.dart';
import 'video_feed_page.dart';

/// 关注页：已关注作者的最新动态 + 关注消息。
///
/// - 动态：视频与图文帖混排，只看已关注作者
/// - 消息：谁关注了我、关注的人发了什么
class FollowPage extends StatefulWidget {
  const FollowPage({super.key});

  @override
  State<FollowPage> createState() => _FollowPageState();
}

class _FollowPageState extends State<FollowPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _openVideo(List<VideoItem> list, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoFeedPage(videos: list, initialIndex: index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final follow = provider.follow;
    final videos = follow.videosOf(provider.videos.items);
    final posts = follow.postsOf(provider.posts.posts);
    final hasFollow = follow.follows.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('关注'),
        actions: [
          RefreshIconAction(
            onRefresh: () async {
              await follow.refresh();
              if (mounted) setState(() {});
            },
          ),
          Stack(
            children: [
              IconButton(
                tooltip: '关注消息',
                onPressed: () => _tab.animateTo(1),
                icon: const Icon(Icons.notifications_none),
              ),
              if (follow.followers.isNotEmpty)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${follow.followers.length}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          height: 1.2),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // 已关注作者
          if (hasFollow)
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.paddingPage, vertical: 12),
                itemCount: follow.follows.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (context, i) {
                  final f = follow.follows[i];
                  return Column(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        child: Text(
                          f.authorName.isNotEmpty
                              ? f.authorName.substring(0, 1)
                              : 'S',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 54,
                        child: Text(
                          f.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.captionStyle(context),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          TabBar(
            controller: _tab,
            labelColor: AppColors.primary,
            indicatorColor: AppColors.primary,
            tabs: const [
              Tab(text: '动态'),
              Tab(text: '消息'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                _buildFeed(context, videos, posts, hasFollow),
                _buildMessages(context, follow, videos, posts),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeed(
    BuildContext context,
    List<VideoItem> videos,
    List<Post> posts,
    bool hasFollow,
  ) {
    if (!hasFollow) {
      return const _Empty(
        icon: Icons.favorite_border,
        title: '还没关注任何人',
        hint: '在社区刷到喜欢的视频，点右侧头像的「+」就能关注',
      );
    }
    if (videos.isEmpty && posts.isEmpty) {
      return const _Empty(
        icon: Icons.inbox_outlined,
        title: '关注的人还没有新动态',
        hint: '他们发视频或帖子后会出现在这里',
      );
    }

    // 视频优先，帖子垫后，保持时间线观感
    final total = videos.length + posts.length;
    return ListView.separated(
      padding: EdgeInsets.all(AppSpacing.paddingPage)
          .copyWith(bottom: kIsWeb ? 172 : AppSpacing.paddingPage),
      itemCount: total,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.gapCard),
      itemBuilder: (context, i) {
        if (i < videos.length) {
          final v = videos[i];
          return VideoCard(
            video: v,
            likeCount: ListenableProvider.of(context).videos.likeCountOf(v),
            onTap: () => _openVideo(videos, i),
          );
        }
        return _MiniPost(post: posts[i - videos.length]);
      },
    );
  }

  Widget _buildMessages(
    BuildContext context,
    FollowStore follow,
    List<VideoItem> videos,
    List<Post> posts,
  ) {
    final followers = follow.followers;
    return ListView(
      padding: EdgeInsets.all(AppSpacing.paddingPage)
          .copyWith(bottom: kIsWeb ? 172 : AppSpacing.paddingPage),
      children: [
        if (followers.isEmpty)
          const _Empty(
            icon: Icons.notifications_none,
            title: '暂无消息',
            hint: '有人关注你、或你关注的人发新作品时，会在这里提醒',
          )
        else ...[
          Text('关注了我', style: AppTextStyles.titleCardStyle(context)),
          const SizedBox(height: 8),
          for (final f in followers)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    child: const Icon(Icons.person_add_alt_1, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${f.authorName} 关注了你',
                      style: AppTextStyles.bodyStyle(context),
                    ),
                  ),
                  Text(f.time, style: AppTextStyles.captionStyle(context)),
                ],
              ),
            ),
        ],
        const SizedBox(height: 16),
        Text('订阅更新', style: AppTextStyles.titleCardStyle(context)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          ),
          child: Text(
            '已关注 ${follow.follows.length} 位创作者 · '
            '共 ${videos.length} 条视频、${posts.length} 篇帖子更新',
            style: AppTextStyles.bodyStyle(context),
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String hint;

  const _Empty({required this.icon, required this.title, required this.hint});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: AppColors.primarySoft),
            const SizedBox(height: 12),
            Text(title, style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: 6),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}

/// 关注页里的帖子小卡
class _MiniPost extends StatelessWidget {
  final Post post;
  const _MiniPost({required this.post});

  @override
  Widget build(BuildContext context) {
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 14,
                  backgroundColor:
                      Theme.of(context).colorScheme.primaryContainer,
                  child: Text(
                    post.authorName.isNotEmpty
                        ? post.authorName.substring(0, 1)
                        : 'S',
                    style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.primary),
                  ),
                ),
                const SizedBox(width: 8),
                Text(post.authorName,
                    style: AppTextStyles.titleCardStyle(context)),
                const Spacer(),
                Text(post.timeText, style: AppTextStyles.captionStyle(context)),
              ],
            ),
            const SizedBox(height: 8),
            Text(post.content,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyStyle(context)),
            if (post.images.isNotEmpty) ...[
              const SizedBox(height: 8),
              AppImage(
                path: post.images.first,
                height: 130,
                radius: AppSpacing.radiusImage,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
