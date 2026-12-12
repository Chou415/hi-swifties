import 'package:flutter/material.dart';

import '../data/album_data.dart';
import '../data/favorite_store.dart';
import '../data/guess_bank.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 成就徽章墙：按专辑年代做成唱片徽章，本机行为数据点亮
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
        icon: Icons.music_note_rounded,
        album: 'Taylor Swift',
        palette: const [Color(0xFF2F6B57), Color(0xFF8FD3B4)],
        name: '初来乍到',
        desc: '登录你的账号，开始博物馆之旅',
        unlocked: auth.isLoggedIn,
        progress: auth.isLoggedIn ? '已登录' : '未登录',
      ),
      _Badge(
        icon: Icons.auto_awesome,
        album: 'Fearless',
        palette: const [Color(0xFFB8862F), Color(0xFFF0D08A)],
        name: '第一声',
        desc: '发布 1 条社区帖子或视频',
        unlocked: myContent >= 1,
        progress: '${myContent > 1 ? 1 : myContent}/1',
      ),
      _Badge(
        icon: Icons.local_florist_rounded,
        album: 'Speak Now',
        palette: const [Color(0xFF5B3A8E), Color(0xFFB79BE0)],
        name: '高产 Swiftie',
        desc: '发布 3 条社区帖子或视频',
        unlocked: myContent >= 3,
        progress: '${myContent > 3 ? 3 : myContent}/3',
      ),
      _Badge(
        icon: Icons.favorite_rounded,
        album: 'Red',
        palette: const [Color(0xFF8E1B1B), Color(0xFFE4635C)],
        name: '评论控',
        desc: '发表 3 条评论',
        unlocked: myComments >= 3,
        progress: '${myComments > 3 ? 3 : myComments}/3',
      ),
      _Badge(
        icon: Icons.camera_alt_rounded,
        album: '1989',
        palette: const [Color(0xFF4F7FA8), Color(0xFFCBE3F2)],
        name: '话痨',
        desc: '发表 10 条评论',
        unlocked: myComments >= 10,
        progress: '${myComments > 10 ? 10 : myComments}/10',
      ),
      _Badge(
        icon: Icons.bolt_rounded,
        album: 'reputation',
        palette: const [Color(0xFF111111), Color(0xFF4A4A4C)],
        name: '收藏控',
        desc: '收藏 5 张专辑',
        unlocked: favorites.length >= 5,
        progress: '${favorites.length > 5 ? 5 : favorites.length}/5',
      ),
      _Badge(
        icon: Icons.favorite_rounded,
        album: 'Lover',
        palette: const [Color(0xFFD94F7A), Color(0xFFF7C6D9)],
        name: '收藏家',
        desc: '收藏全部官方专辑（${AlbumData.albums.length} 张）',
        unlocked:
            favorites.isNotEmpty && favorites.length >= AlbumData.albums.length,
        progress: '${favorites.length}/${AlbumData.albums.length}',
      ),
      _Badge(
        icon: Icons.park_rounded,
        album: 'folklore',
        palette: const [Color(0xFF5E5E5A), Color(0xFFD8D5CC)],
        name: '一周坚持',
        desc: '连续签到 7 天',
        unlocked: user.signStreak >= 7,
        progress: '${user.signStreak > 7 ? 7 : user.signStreak}/7',
      ),
      _Badge(
        icon: Icons.nightlight_round,
        album: 'evermore',
        palette: const [Color(0xFF6B4227), Color(0xFFD9A97C)],
        name: '榜上有名',
        desc: '帖子进入热度榜前十',
        unlocked: inTop10,
        progress: inTop10 ? '上榜' : '未上榜',
      ),
      _Badge(
        icon: Icons.bedtime_rounded,
        album: 'Midnights',
        palette: const [Color(0xFF1F2140), Color(0xFF6E6BA8)],
        name: '投稿人',
        desc: '投稿 1 张专辑数据',
        unlocked: userAlbums.albums.isNotEmpty,
        progress: userAlbums.albums.isNotEmpty ? '已投稿' : '未投稿',
      ),
      _Badge(
        icon: Icons.edit_note_rounded,
        album: 'The Tortured Poets Department',
        palette: const [Color(0xFF6B6257), Color(0xFFF3EBDD)],
        name: '午夜常客',
        desc: '连续签到 14 天，把午夜熬成诗',
        unlocked: user.signStreak >= 14,
        progress: '${user.signStreak > 14 ? 14 : user.signStreak}/14',
      ),
    ];

    // 时代见证者：点亮 8 枚以上，属于「集齐才给」的收官徽章
    final litBeforeMeta = badges.where((b) => b.unlocked).length;
    badges.add(_Badge(
      icon: Icons.theater_comedy_rounded,
      album: 'The Life of a Showgirl',
      palette: const [Color(0xFFC2571A), Color(0xFFFFC46B)],
      name: '时代见证者',
      desc: '点亮 8 枚徽章，见证 2006–2026 的二十年',
      unlocked: litBeforeMeta >= 8,
      progress: '$litBeforeMeta/8',
    ));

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
                colors: [Color(0xFF3D2A3F), AppColors.primary, Color(0xFFF4A6C6)],
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: Row(
              children: [
                const Icon(Icons.album_rounded, color: Colors.white, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$unlockedCount / ${badges.length} 张唱片已点亮',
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
          const Text('按 Era 原色划分', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kGuessEras.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final e = kGuessEras[i];
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [e.color, e.color2]),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Text(e.short,
                        style: const TextStyle(fontSize: 9.5, color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Text(
            '十二个时代，十二张唱片徽章',
            style: AppTextStyles.captionStyle(context).copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: AppSpacing.gapSmall,
              crossAxisSpacing: AppSpacing.gapSmall,
              childAspectRatio: 0.70,
            ),
            itemCount: badges.length,
            itemBuilder: (context, i) => _BadgeTile(badge: badges[i]),
          ),
        ],
      ),
    );
  }
}

String _eraElements(String album) => switch (album) {
      'Taylor Swift' => '吉他 · 牛仔靴 · 13',
      'Fearless' => '金色 · 星光 · 13',
      'Speak Now' => '紫裙 · 城堡 · 亲笔',
      'Red' => '围巾 · 秋叶 · 红唇',
      '1989' => '拍立得 · 海鸥 · 纸飞机',
      'reputation' => '蛇 · 报纸 · 黑',
      'Lover' => '爱心 · 彩虹 · 小屋',
      'folklore' => '开衫 · 镜球 · 森林',
      'evermore' => '格纹 · 枯树 · 羽毛笔',
      'Midnights' => '时钟 · 月亮 · 星星',
      'The Tortured Poets Department' => '打字机 · 诗稿 · 幽灵',
      'The Life of a Showgirl' => '舞台 · 羽毛 · 橙',
      _ => '',
    };

class _Badge {
  final IconData icon;

  /// 对应的专辑 / 年代，徽章按这个上色
  final String album;
  final List<Color> palette;
  final String name;
  final String desc;
  final bool unlocked;

  /// 进度文案（1/3、5/12…），比只写「未解锁」更让人知道差多少
  final String progress;

  const _Badge({
    required this.icon,
    required this.album,
    required this.palette,
    required this.name,
    required this.desc,
    required this.unlocked,
    this.progress = '',
  });
}

/// 一张「唱片徽章」：外圈是专辑配色，盘面画纹路，中间是时代图标
class _BadgeTile extends StatelessWidget {
  final _Badge badge;

  const _BadgeTile({required this.badge});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = badge.unlocked;
    final colors = on
        ? badge.palette
        : [theme.colorScheme.surfaceContainerHighest, theme.colorScheme.surfaceContainerHighest];

    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      onTap: () => showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('${badge.name} · ${badge.album}'),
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
        padding: const EdgeInsets.fromLTRB(6, 7, 6, 7),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          gradient: on
              ? LinearGradient(
                  begin: Alignment.topCenter, end: Alignment.bottomCenter,
                  colors: [colors.last.withValues(alpha: .20), AppColors.card(context)],
                  stops: const [0, .52],
                )
              : null,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(
            color: on ? colors.first.withValues(alpha: 0.58) : theme.dividerColor.withValues(alpha: 0.4),
            width: 1.2,
          ),
          boxShadow: AppSpacing.cardShadow,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              height: 3,
              margin: const EdgeInsets.only(bottom: 7, left: 4, right: 4),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: on ? colors : [theme.dividerColor, theme.dividerColor]),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            _Disc(icon: badge.icon, colors: colors, lit: on),
            const SizedBox(height: 7),
            Text(
              badge.name,
              style: AppTextStyles.bodyStyle(context).copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: on ? null : theme.colorScheme.outline,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 1),
            Text(
              badge.album,
              style: TextStyle(
                fontSize: 9,
                letterSpacing: 0.2,
                fontWeight: FontWeight.w500,
                color: on ? colors.first.withValues(alpha: 0.9) : theme.colorScheme.outlineVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              _eraElements(badge.album),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 7.5,
                height: 1.2,
                color: on ? colors.first.withValues(alpha: .72) : theme.colorScheme.outlineVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              on ? '已点亮' : (badge.progress.isEmpty ? '未解锁' : badge.progress),
              style: TextStyle(
                fontSize: 10,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
                color: on ? colors.last : theme.colorScheme.outline,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 唱片盘面：渐变底 + 同心纹 + 白色中心标
class _Disc extends StatelessWidget {
  final IconData icon;
  final List<Color> colors;
  final bool lit;

  const _Disc({required this.icon, required this.colors, required this.lit});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context).width / 3 - 34;
    final d = size.clamp(52.0, 70.0);
    return SizedBox(
      width: d,
      height: d,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: d,
            height: d,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: SweepGradient(
                colors: [colors.first, colors.last, colors.first],
                stops: const [0.0, 0.55, 1.0],
              ),
              boxShadow: lit
                  ? [
                      BoxShadow(
                        color: colors.first.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
          ),
          // 黑胶纹路：两圈细描边，模拟沟槽
          for (final f in const [0.84, 0.68])
            Container(
              width: d * f,
              height: d * f,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: lit ? 0.20 : 0.10),
                  width: 1,
                ),
              ),
            ),
          Container(
            width: d * 0.46,
            height: d * 0.46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: lit ? 0.92 : 0.55),
            ),
            child: Icon(
              icon,
              size: d * 0.24,
              color: lit ? colors.first : Colors.black45,
            ),
          ),
        ],
      ),
    );
  }
}
