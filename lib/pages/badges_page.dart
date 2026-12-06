import 'package:flutter/material.dart';

import '../data/album_data.dart';
import '../data/favorite_store.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 成就徽章墙：根据本机行为数据点亮徽章
class BadgesPage extends StatelessWidget {
  const BadgesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final auth = provider.auth;
    final posts = provider.posts;
    final comments = provider.comments;
    final favorites = (provider.store as FavoriteStore).favorites;
    final user = provider.user;
    final userAlbums = provider.userAlbums;
    final videos = provider.videos;

    // 昵称可以改，账号 id 不会变：先按 id 认人，老数据再退回昵称
    final nick = auth.displayName;
    final myId = auth.remoteUser?.userId ?? '';
    bool isMine(String authorId, String authorName) =>
        (myId.isNotEmpty && authorId == myId) ||
        (nick.isNotEmpty && authorName == nick);

    final myPosts =
        posts.posts.where((p) => isMine(p.authorId, p.authorName)).length;
    // 视频也算「社区内容」：只发视频不发帖的人不该卡在第一枚徽章
    final myVideos = videos.items
        .where((v) => isMine(v.authorId, v.authorName))
        .length;
    final myContent = myPosts + myVideos;
    final myComments = comments.comments
        .where((c) => nick.isNotEmpty && c.authorName == nick)
        .length;
    final ranked = posts.hotRank((id) => comments.countForPost(id));
    final inTop10 = ranked.take(10).any((p) => isMine(p.authorId, p.authorName));

    final badges = <_Badge>[
      _Badge(
        icon: Icons.person_outline,
        name: '初来乍到',
        desc: '登录你的账号，开始博物馆之旅',
        unlocked: auth.isLoggedIn,
        progress: auth.isLoggedIn ? '已登录' : '未登录',
      ),
      _Badge(
        icon: Icons.forum_outlined,
        name: '第一声',
        desc: '发布 1 条社区帖子或视频',
        unlocked: myContent >= 1,
        progress: '${myContent > 1 ? 1 : myContent}/1',
      ),
      _Badge(
        icon: Icons.campaign_outlined,
        name: '高产 Swiftie',
        desc: '发布 3 条社区帖子或视频',
        unlocked: myContent >= 3,
        progress: '${myContent > 3 ? 3 : myContent}/3',
      ),
      _Badge(
        icon: Icons.chat_bubble_outline,
        name: '评论控',
        desc: '发表 3 条评论',
        unlocked: myComments >= 3,
        progress: '${myComments > 3 ? 3 : myComments}/3',
      ),
      _Badge(
        icon: Icons.comment_outlined,
        name: '话痨',
        desc: '发表 10 条评论',
        unlocked: myComments >= 10,
        progress: '${myComments > 10 ? 10 : myComments}/10',
      ),
      _Badge(
        icon: Icons.bookmark_outline,
        name: '收藏控',
        desc: '收藏 5 张专辑',
        unlocked: favorites.length >= 5,
        progress: '${favorites.length > 5 ? 5 : favorites.length}/5',
      ),
      _Badge(
        icon: Icons.album_outlined,
        name: '收藏家',
        desc: '收藏全部官方专辑（${AlbumData.albums.length} 张）',
        unlocked:
            favorites.isNotEmpty && favorites.length >= AlbumData.albums.length,
        progress: '${favorites.length}/${AlbumData.albums.length}',
      ),
      _Badge(
        icon: Icons.calendar_month_outlined,
        name: '一周坚持',
        desc: '连续签到 7 天',
        unlocked: user.signStreak >= 7,
        progress: '${user.signStreak > 7 ? 7 : user.signStreak}/7',
      ),
      _Badge(
        icon: Icons.whatshot,
        name: '榜上有名',
        desc: '帖子进入热度榜前十',
        unlocked: inTop10,
        progress: inTop10 ? '上榜' : '未上榜',
      ),
      _Badge(
        icon: Icons.upload_outlined,
        name: '投稿人',
        desc: '投稿 1 张专辑数据',
        unlocked: userAlbums.albums.isNotEmpty,
        progress: userAlbums.albums.isNotEmpty ? '已投稿' : '未投稿',
      ),
    ];

    final unlockedCount = badges.where((b) => b.unlocked).length;

    return Scaffold(
      appBar: AppBar(title: const Text('成就徽章')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.paddingCard),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primary, Color(0xFFF4A6C6)],
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: Row(
              children: [
                const Icon(Icons.emoji_events, color: Colors.white, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$unlockedCount / ${badges.length} 枚已点亮',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '连续签到 ${user.signStreak} 天 · 积分 ${user.points}',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapCard),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: AppSpacing.gapSmall,
              crossAxisSpacing: AppSpacing.gapSmall,
              childAspectRatio: 0.9,
            ),
            itemCount: badges.length,
            itemBuilder: (context, i) => _BadgeTile(badge: badges[i]),
          ),
        ],
      ),
    );
  }
}

class _Badge {
  final IconData icon;
  final String name;
  final String desc;
  final bool unlocked;

  /// 进度文案（1/3、5/12…），比只写「未解锁」更让人知道差多少
  final String progress;

  const _Badge({
    required this.icon,
    required this.name,
    required this.desc,
    required this.unlocked,
    this.progress = '',
  });
}

class _BadgeTile extends StatelessWidget {
  final _Badge badge;

  const _BadgeTile({required this.badge});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      onTap: () => showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text(badge.name),
          content: Text(badge.desc),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('知道了'),
            ),
          ],
        ),
      ),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: badge.unlocked
              ? AppColors.primaryLight
              : theme.cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(
            color: badge.unlocked
                ? AppColors.primarySoft
                : Colors.transparent,
            width: 1.4,
          ),
          boxShadow: AppSpacing.cardShadow,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              badge.icon,
              size: 30,
              color: badge.unlocked
                  ? AppColors.primary
                  : theme.colorScheme.outlineVariant,
            ),
            const SizedBox(height: 8),
            Text(
              badge.name,
              style: AppTextStyles.bodyStyle(context).copyWith(
                fontWeight: FontWeight.w600,
                color: badge.unlocked
                    ? null
                    : theme.colorScheme.outline,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              badge.unlocked ? '已点亮' : (badge.progress.isEmpty ? '未解锁' : badge.progress),
              style: AppTextStyles.captionStyle(context).copyWith(
                color: badge.unlocked
                    ? AppColors.primary
                    : theme.colorScheme.outline,
                fontWeight: badge.unlocked ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
