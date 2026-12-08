import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/post_store.dart';
import '../data/topic_utils.dart';
import '../main.dart';
import '../models/post.dart';
import '../models/video_item.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/video_url.dart';
import '../widgets/adaptive_photo.dart';
import '../widgets/app_image.dart';
import '../widgets/ui_kit.dart';
import '../widgets/video_card.dart';
import 'compose_post_page.dart';
import 'hot_rank_page.dart';
import 'post_detail_page.dart';
import 'topic_board_page.dart';
import 'video_edit_page.dart';
import 'video_feed_page.dart';
import 'video_player_page.dart';

/// 社区 Feed 页面：话题榜 + 话题筛选 + 图文帖子（可点赞/收藏）
class CommunityPage extends StatefulWidget {
  const CommunityPage({super.key});

  @override
  State<CommunityPage> createState() => _CommunityPageState();
}

class _CommunityPageState extends State<CommunityPage> {
  String _tag = '全部';
  String? _topic; // 当前选中的话题（不含 # 号）

  static const List<String> _tags = ['全部', '专辑', '巡演', '歌曲'];

  Future<void> _openCompose() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ComposePostPage()),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openVideoCompose() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const VideoEditPage()),
    );
    if (mounted) setState(() {});
  }

  /// 点视频卡片直接进播放页并自动播，不再先落到滑动列表里多点一次
  Future<void> _openVideo(BuildContext context, VideoItem video) async {
    final url = ListenableProvider.of(context).videos.playUrl(video);
    if (VideoUrl.isPlayable(url)) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => VideoPlayerPage(video: video)),
      );
      return;
    }
    final ok = await NativeBridge.openUrl(url);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '正在用浏览器打开' : '这条视频暂时打不开')),
    );
  }

  /// 图文与视频交错混排：每 2 帖插 1 条视频，避免某一种刷屏
  List<Object> _merge(List<Post> posts, List<VideoItem> videos) {
    final out = <Object>[];
    var vi = 0;
    for (var i = 0; i < posts.length; i++) {
      out.add(posts[i]);
      if (i % 2 == 0 && vi < videos.length) out.add(videos[vi++]);
    }
    while (vi < videos.length) {
      out.add(videos[vi++]);
    }
    return out;
  }

  Widget _buildFeed(BuildContext context, List<Post> posts) {
    final provider = ListenableProvider.of(context);
    final videos = (_tag == '全部' && _topic == null)
        ? provider.videos.items
        : const <VideoItem>[];
    final items = _merge(posts, videos);

    if (items.isEmpty) {
      return Center(
        child: Text('这个话题下还没有帖子', style: AppTextStyles.captionStyle(context)),
      );
    }

    return ListView.separated(
      padding: EdgeInsets.all(AppSpacing.paddingPage)
          .copyWith(bottom: bottomNavInset(context) + 8),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.gapCard),
      itemBuilder: (context, i) {
        final it = items[i];
        if (it is VideoItem) {
          return VideoCard(
            video: it,
            likeCount: provider.videos.likeCountOf(it),
            onTap: () => _openVideo(context, it),
          );
        }
        return _PostCard(post: it as Post);
      },
    );
  }

  Future<void> _openTopicBoard(List<TopicStat> topics) async {
    final picked = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => TopicBoardPage(topics: topics)),
    );
    if (picked != null && mounted) {
      setState(() => _topic = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final all = provider.posts.posts;
    final topics = TopicUtils.rank(all);

    var filtered = _topic == null ? provider.posts.byTag(_tag) : all;
    if (_topic != null) {
      filtered = filtered.where((p) => TopicUtils.belongs(p, _topic)).toList();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('社区'),
        actions: [
          RefreshIconAction(
            onRefresh: () async {
              await provider.posts.refresh();
              if (mounted) setState(() {});
            },
          ),
          IconButton(
            tooltip: '热度榜',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HotRankPage()),
            ),
            icon: const Icon(Icons.leaderboard_outlined),
          ),
          IconButton(
            tooltip: '话题榜',
            onPressed: () => _openTopicBoard(topics),
            icon: const Icon(Icons.local_fire_department_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          // 话题榜横条
          if (topics.isNotEmpty) _TopicStrip(
            topics: topics.take(8).toList(),
            active: _topic,
            onTap: (t) => setState(() => _topic = _topic == t ? null : t),
            onMore: () => _openTopicBoard(topics),
          ),
          // 分类标签栏
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.paddingPage),
              itemCount: _tags.length,
              separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.gapSmall),
              itemBuilder: (context, i) {
                final active = _tags[i] == _tag && _topic == null;
                return ChoiceChip(
                  label: Text(_tags[i]),
                  selected: active,
                  onSelected: (_) => setState(() {
                    _tag = _tags[i];
                    _topic = null;
                  }),
                  backgroundColor: Theme.of(context).cardTheme.color,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: active
                        ? Theme.of(context).colorScheme.onPrimary
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                  side: BorderSide.none,
                );
              },
            ),
          ),
          if (_topic != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.paddingPage),
              child: Row(
                children: [
                  Text(
                    '正在看 #$_topic',
                    style: AppTextStyles.captionStyle(context),
                  ),
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () => setState(() => _topic = null),
                    child: const Icon(Icons.close, size: 14),
                  ),
                  const Spacer(),
                  Text(
                    '${filtered.length} 帖',
                    style: AppTextStyles.captionStyle(context),
                  ),
                ],
              ),
            ),
          Expanded(child: _buildFeed(context, filtered)),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FloatingActionButton.small(
            heroTag: 'fab-video',
            tooltip: '投稿视频',
            onPressed: _openVideoCompose,
            backgroundColor: AppColors.card(context),
            child: const Icon(Icons.videocam_outlined,
                color: AppColors.primary),
          ),
          const SizedBox(height: 10),
          FloatingActionButton(
            heroTag: 'fab-post',
            tooltip: '发图文',
            onPressed: _openCompose,
            backgroundColor: AppColors.primary,
            child: const Icon(Icons.add, color: Colors.white),
          ),
        ],
      ),
    );
  }
}

/// 话题榜横条
class _TopicStrip extends StatelessWidget {
  final List<TopicStat> topics;
  final String? active;
  final ValueChanged<String> onTap;
  final VoidCallback onMore;

  const _TopicStrip({
    required this.topics,
    required this.active,
    required this.onTap,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.paddingPage,
            4,
            AppSpacing.paddingPage,
            6,
          ),
          child: Row(
            children: [
              const Icon(Icons.whatshot, size: 16, color: AppColors.primary),
              const SizedBox(width: 4),
              Text('话题榜', style: AppTextStyles.titleCardStyle(context)),
              const Spacer(),
              GestureDetector(
                onTap: onMore,
                child: Text('全部 ›', style: AppTextStyles.captionStyle(context)),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.paddingPage),
            itemCount: topics.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final t = topics[i];
              final selected = active == t.topic;
              return GestureDetector(
                onTap: () => onTap(t.topic),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? AppColors.primary
                        : Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                  ),
                  child: Text(
                    '${i < 3 ? '🔥' : ''}${t.tag} ${t.count}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: selected
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
      ],
    );
  }
}

class _PostCard extends StatefulWidget {
  final Post post;

  const _PostCard({required this.post});

  @override
  State<_PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<_PostCard> {
  Future<void> _like(PostStore store) async {
    final pending = store.toggleLike(widget.post.id);
    if (mounted) setState(() {}); // 乐观值先上屏，不等网络
    await pending;
    if (!mounted) return;
    setState(() {});
    final err = store.takeActionError();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  Future<void> _bookmark(PostStore store) async {
    final pending = store.toggleBookmark(widget.post.id);
    if (mounted) setState(() {});
    final added = await pending;
    if (!mounted) return;
    setState(() {});
    final err = store.takeActionError();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? (added ? '已收藏这条帖子' : '已取消收藏'))),
    );
  }

  /// 按帖子版式渲染配图：横版 16:9 / 竖版 3:4 / 自适应三宫格
  Widget _buildPostImages(BuildContext context, List<String> images) {
    final layout = widget.post.layout;

    if (layout == 'wide') {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.radiusImage),
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Row(
            children: [
              for (var i = 0; i < images.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i == images.length - 1 ? 0 : 2),
                    child: AppImage(path: images[i], fit: BoxFit.cover),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (layout == 'tall') {
      final width = MediaQuery.of(context).size.width * 0.62;
      return Align(
        alignment: Alignment.centerLeft,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radiusImage),
          child: SizedBox(
            width: width,
            child: AspectRatio(
              aspectRatio: 3 / 4,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppImage(path: images.first, fit: BoxFit.cover),
                  if (images.length > 1)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '+${images.length - 1}',
                          style: const TextStyle(color: Colors.white, fontSize: 11),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    // 自适应版式：单图按真实比例完整展示；多图保持三宫格/横排
    if (images.length == 1) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.radiusImage),
        child: AdaptivePhoto(
          path: images.first,
          fit: BoxFit.cover,
          maxHeight: 460,
        ),
      );
    }

    return SizedBox(
      height: 150,
      child: Row(
        children: [
          for (final img in images)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: AppImage(path: img, height: 150, radius: AppSpacing.radiusImage),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final store = provider.posts as PostStore;
    final post = widget.post;
    final images = post.images.take(post.layout == 'auto' ? 3 : 4).toList();
    final liked = store.isLiked(post.id);
    final bookmarked = store.isBookmarked(post.id);
    final commentCount = provider.comments.countForPost(post.id);

    return GestureDetector(
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
        );
        if (mounted) setState(() {});
      },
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
            // 头部：头像 + 昵称 + 时间
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                  child: Icon(
                    Icons.person,
                    size: 18,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: AppSpacing.gapSmall),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(post.authorName, style: AppTextStyles.titleCardStyle(context)),
                      Text(post.timeText, style: AppTextStyles.captionStyle(context)),
                    ],
                  ),
                ),
                if (post.tag != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                    ),
                    child: Text(
                      '#${post.tag}',
                      style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            Text(post.content, style: AppTextStyles.bodyStyle(context)),
            if (images.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.gapSmall),
              _buildPostImages(context, images),
            ],
            const SizedBox(height: AppSpacing.gapSmall),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _ActButton(
                  icon: liked ? Icons.favorite : Icons.favorite_border,
                  color: liked ? const Color(0xFFE0245E) : null,
                  count: store.likesOf(post),
                  onTap: () => _like(store),
                ),
                _ActButton(
                  icon: Icons.chat_bubble_outline,
                  count: commentCount,
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
                    );
                    if (mounted) setState(() {});
                  },
                ),
                _ActButton(
                  icon: bookmarked ? Icons.bookmark : Icons.bookmark_border,
                  color: bookmarked ? AppColors.primary : null,
                  count: store.bookmarksOf(post),
                  onTap: () => _bookmark(store),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ActButton extends StatelessWidget {
  final IconData icon;
  final int count;
  final Color? color;
  final VoidCallback onTap;

  const _ActButton({
    required this.icon,
    required this.count,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(
              icon,
              size: 20,
              color: color ?? Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(width: 4),
            Text('$count', style: AppTextStyles.captionStyle(context)),
          ],
        ),
      ),
    );
  }
}
