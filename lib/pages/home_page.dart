import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/album_data.dart';
import '../data/honors_api.dart';
import '../main.dart';
import '../models/album.dart';
import '../models/post.dart';
import '../models/story.dart';
import '../models/video_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/video_url.dart';
import '../widgets/adaptive_photo.dart';
import '../widgets/app_image.dart';
import '../widgets/ui_kit.dart';
import 'album_detail_page.dart';
import 'album_museum_page.dart';
import 'honors_page.dart';
import 'meet_page.dart';
import 'auth_page.dart';
import 'compose_post_page.dart';
import 'compose_story_page.dart';
import 'news_page.dart';
import 'notifications_page.dart';
import 'post_detail_page.dart';
import 'search_page.dart';
import 'story_viewer_page.dart';
import 'user_profile_page.dart';
import 'video_feed_page.dart';

/// 首页 · 社交动态流：手写标题 + Story 环 + 三档切换 + 图文/视频混排
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int _tab = 0;

  Future<void> _refreshAll() async {
    final provider = ListenableProvider.of(context);
    try {
      await Future.wait([
        provider.posts.refresh(),
        provider.videos.refresh(),
        provider.news.refresh(),
      ]);
    } catch (_) {}
    if (mounted) setState(() {});
  }

  void _push(Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  Album? _album(String title) {
    for (final a in AlbumData.albums) {
      if (a.title.toLowerCase() == title.toLowerCase()) return a;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final posts = provider.posts.posts;
    final videos = provider.videos.items;
    // 关注判定：ID 和昵称双兜底（视频作者 ID 可能是邮箱，帖子作者 ID 是用户 uuid）
    bool isFollowed(String id, String name) =>
        provider.follow.isFollowing(id, name);
    final user = provider.user;

    // 三个 tab 各自的数据
    List<Object> feed;
    if (_tab == 1) {
      final fp = posts
          .where((p) => isFollowed(p.authorId, p.authorName))
          .toList();
      final fv = videos
          .where((v) => isFollowed(v.authorId, v.authorName))
          .toList();
      feed = _interleave(fp, fv);
    } else if (_tab == 2) {
      feed = videos;
    } else {
      feed = _interleave(posts, videos);
    }

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(bottom: bottomNavInset(context)),
          children: [
            _header(context, _myAvatar(user.avatarPath, provider)),
            const SizedBox(height: 14),
            _stories(),
            const SizedBox(height: 14),
            _honorsStrip(context),
            const SizedBox(height: 12),
            _meetStrip(context),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SegmentedPill(
                labels: const ['推荐', '关注', '视频'],
                index: _tab,
                onChanged: (i) => setState(() => _tab = i),
              ),
            ),
            const SizedBox(height: 14),
            if (provider.posts.hasLoadError && feed.isNotEmpty)
              _FeedNotice(text: '网络异常，正在显示上次加载的内容', onRetry: _refreshAll),
            if (feed.isEmpty)
              _emptyHint()
            else
              for (final item in feed)
                if (item is Post)
                  _FeedPostCard(
                    post: item,
                    followed: isFollowed(item.authorId, item.authorName),
                    onFollow: () async {
                      final following = await provider.follow.toggle(
                        authorId: item.authorId,
                        authorName: item.authorName,
                      );
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          duration: const Duration(seconds: 2),
                          content: Text(following
                              ? '已关注 ${item.authorName}'
                              : '已取消关注 ${item.authorName}'),
                        ),
                      );
                    },
                  )
                else if (item is VideoItem)
                  _FeedVideoCard(
                    video: item,
                    onTap: () => _push(VideoFeedPage(
                      videos: videos,
                      initialIndex: videos.indexOf(item),
                    )),
                  ),
          ],
        ),
      ),
    );
  }


  /// 首页线下活动入口：Swifties Meet
  Widget _meetStrip(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: () => _push(const MeetPage()),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFE9EC), Color(0xFFF3E6FA)],
            ),
            border: Border.all(color: const Color(0x33E5636E)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFE5636E), Color(0xFFB565D8)]),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.groups_2_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Swifties Meet · 线下见面会',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF5C3A44)),
                    ),
                    SizedBox(height: 3),
                    Text(
                      '同城报名 · 审核 · 签到码，一场活动全流程',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF8E6A76)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFFB08A96)),
            ],
          ),
        ),
      ),
    );
  }

  /// 首页荣誉纪念日入口：今天是什么日子、生日倒计时，点进荣誉馆看完整内容
  Widget _honorsStrip(BuildContext context) {
    final info = HonorLocal.build();
    final b = info.birthday;
    final today = info.todayItems.isNotEmpty ? info.todayItems.first : null;
    final next = info.upcoming.isEmpty ? null : info.upcoming.first;

    final String main;
    if (b.isToday) {
      main = 'Taylor ${b.turningAge} 岁生日快乐';
    } else if (today != null) {
      main = '今天 ·《${today.title}》第 ${info.today.year - today.date.year} 周年';
    } else if (b.daysUntil <= 3) {
      main = b.daysUntil == 1 ? '明天是 Taylor 的 ${b.turningAge} 岁生日' : '还有 ${b.daysUntil} 天到 Taylor 生日';
    } else {
      main = '距 Taylor ${b.turningAge} 岁生日还有 ${b.daysUntil} 天';
    }
    final sub = today != null
        ? '点开看荣誉墙、专辑纪念日与本周榜单'
        : (b.daysUntil <= 3
            ? '荣誉 · 纪念日 · 榜单 · 鸣谢'
            : (next == null ? '荣誉 · 纪念日 · 榜单 · 鸣谢' : '下一个纪念日：《${next.title}》${next.daysUntil} 天后'));

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GestureDetector(
        onTap: () => _push(const HonorsPage()),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 13, 12, 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFF1E6), Color(0xFFFCEBEF)],
            ),
            border: Border.all(color: const Color(0x33D4A373)),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFF3D3A2), Color(0xFFD4A373)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.emoji_events_outlined, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      main,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF6B4A3A),
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF9A7A6A)),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFFB08A72)),
            ],
          ),
        ),
      ),
    );
  }

  /// 自己头像：本机路径失效时用线上地址，避免首页右上角一直是灰头像
  String _myAvatar(String local, dynamic provider) {
    final remote = (provider.auth.remoteUser?.avatar as String?) ?? '';
    if (remote.startsWith('http') &&
        (local.isEmpty || (!local.startsWith('http') && !local.startsWith('assets/')))) {
      return remote;
    }
    return local.isNotEmpty ? local : remote;
  }

  /// 图文与视频交替：每 2 条帖子插 1 条视频
  List<Object> _interleave(List<Post> p, List<VideoItem> v) {
    final out = <Object>[];
    var vi = 0;
    for (var i = 0; i < p.length; i++) {
      out.add(p[i]);
      if ((i + 1) % 2 == 0 && vi < v.length) out.add(v[vi++]);
    }
    while (vi < v.length) out.add(v[vi++]);
    return out;
  }

  Widget _header(BuildContext context, String avatar) {
    return Padding(
      // 手写字形的上缘会超出文本行，顶部多留一点，避免贴着屏幕被裁
      padding: const EdgeInsets.fromLTRB(18, 26, 18, 0),
      child: Row(
        children: [
          const HandwrittenTitle('Hi, Swifties', size: 31),
          const Spacer(),
          RefreshGhostButton(onRefresh: _refreshAll),
          const SizedBox(width: 9),
          CircleGhostButton(
            icon: Icons.search,
            onTap: () => _push(const SearchPage()),
          ),
          const SizedBox(width: 9),
          CircleGhostButton(
            icon: Icons.notifications_none,
            onTap: () => _push(const NotificationsPage()),
          ),
          const SizedBox(width: 9),
          CircleGhostButton(
            child: ClipOval(
              child: avatar.isEmpty
                  ? const AppImage(
                      path: 'assets/avatars/avatar_1.png',
                      width: 38,
                      height: 38,
                    )
                  : AppImage(path: avatar, width: 38, height: 38),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stories() {
    final provider = ListenableProvider.of(context);
    final myId = provider.auth.remoteUser?.userId ?? '';
    final mine = myId.isEmpty ? null : provider.stories.groupOf(myId);

    final items = <Widget>[
      // 我的故事：没发过就点进发布，发过就点开看自己
      StoryBubble(
        label: '我的故事',
        imagePath: mine?.latest.mediaUrl ?? 'assets/banners/eras_collage.jpg',
        showPlus: mine == null,
        onTap: () => mine == null
            ? _composeStory()
            : _openStories(mine),
      ),
    ];

    // 别人的故事
    for (final g in provider.stories.groups.where((g) => g.userId != myId).take(8)) {
      items.add(StoryBubble(
        label: g.userName,
        imagePath: g.latest.mediaUrl,
        onTap: () => _openStories(g),
      ));
    }

    for (final name in const ['Eras', 'Lover', '1989', 'Folklore', 'Midnights']) {
      final album = _album(name);
      items.add(StoryBubble(
        label: name,
        imagePath: album?.coverAsset ?? 'assets/banners/eras_collage.jpg',
        onTap: album == null ? null : () => _push(AlbumDetailPage(album: album)),
      ));
    }
    items.add(StoryBubble(
      label: '博物馆',
      imagePath: 'assets/banners/eras_collage.jpg',
      onTap: () => _push(const AlbumMuseumPage()),
    ));

    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (_, i) => items[i],
      ),
    );
  }

  Future<void> _composeStory() async {
    final provider = ListenableProvider.of(context);
    if (!provider.auth.usingBackend) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('现在连不上服务器，故事要联网才能发')),
      );
      return;
    }
    if (!provider.auth.isLoggedIn) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AuthPage()),
      );
      if (!provider.auth.isLoggedIn) return;
    }
    if (!mounted) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const ComposeStoryPage()),
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('故事已发布，24 小时后自动消失')),
      );
    }
  }

  Future<void> _openStories(StoryGroup group) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => StoryViewerPage(stories: group.stories),
      ),
    );
    // 看完回来顺手拉一次，别人刚发的能立刻出现在圈里
    if (mounted) ListenableProvider.of(context).stories.load();
  }

  Widget _emptyHint() {
    final store = ListenableProvider.of(context).posts;
    // 有后端但加载失败时，不能再假装"没内容"，明确告诉用户是网络问题并给重试
    if (store.hasLoadError) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 40, 16, 40),
        child: Column(
          children: [
            Icon(Icons.cloud_off, size: 34, color: AppColors.primarySoft),
            const SizedBox(height: 10),
            Text('网络异常，内容没加载出来',
                style: AppTextStyles.captionStyle(context)),
            const SizedBox(height: 6),
            Text(
              store.lastError ?? '',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: AppTextStyles.captionStyle(context),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: _refreshAll,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('重试'),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 40, 16, 40),
      child: Column(
        children: [
          Icon(Icons.auto_awesome, size: 34, color: AppColors.primarySoft),
          const SizedBox(height: 10),
          Text(
            _tab == 1 ? '还没关注谁，去社区逛逛' : '这里还没有内容，发第一条吧',
            style: AppTextStyles.captionStyle(context),
          ),
        ],
      ),
    );
  }
}

/// 列表顶部的轻提示条（加载失败但还有旧内容时展示）
class _FeedNotice extends StatelessWidget {
  final String text;
  final VoidCallback onRetry;

  const _FeedNotice({required this.text, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.primarySoft.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off, size: 16, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.captionStyle(context)),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('重试'),
          ),
        ],
      ),
    );
  }
}

/// 图文帖卡片
class _FeedPostCard extends StatelessWidget {
  final Post post;
  final bool followed;
  final VoidCallback onFollow;

  const _FeedPostCard({
    required this.post,
    required this.followed,
    required this.onFollow,
  });

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final liked = provider.posts.isLiked(post.id);
    final bookmarked = provider.posts.isBookmarked(post.id);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
      ),
      child: Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14D98A90),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => UserProfilePage(
                      authorId: post.authorId,
                      authorName: post.authorName,
                      avatar: post.authorAvatar,
                    ),
                  ),
                ),
                child: ClipOval(
                  child: AppImage(
                    path: post.authorAvatar,
                    width: 38,
                    height: 38,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => UserProfilePage(
                                  authorId: post.authorId,
                                  authorName: post.authorName,
                                  avatar: post.authorAvatar,
                                ),
                              ),
                            ),
                            child: Text(
                            post.authorName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                        if (followed) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified,
                              size: 13, color: Color(0xFF4C9AFF)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      post.timeText,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textHint,
                      ),
                    ),
                  ],
                ),
              ),
              if (!followed)
                GradientPillButton(label: '关注', onTap: onFollow)
              else
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.primarySoft),
                  ),
                  child: const Text(
                    '已关注',
                    style: TextStyle(fontSize: 12, color: AppColors.primary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
            ),
            child: Text(
              post.content,
              style: TextStyle(
                fontSize: 14,
                height: 1.55,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          if (post.tag != null && post.tag!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '#${post.tag!.replaceAll('#', '').trim()}',
              style: const TextStyle(
                fontSize: 13,
                color: Color(0xFFE5636E),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (post.images.isNotEmpty) ...[
            const SizedBox(height: 10),
            _PhotoGrid(images: post.images),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              _ActButton(
                icon: liked ? Icons.favorite : Icons.favorite_border,
                color: liked ? const Color(0xFFF2635F) : Theme.of(context).colorScheme.onSurfaceVariant,
                label: '${provider.posts.likesOf(post)} 赞',
                onTap: () async {
                  await provider.posts.toggleLike(post.id);
                  final err = provider.posts.takeActionError();
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
              ),
              const SizedBox(width: 14),
              _ActButton(
                icon: Icons.chat_bubble_outline,
                label: '${post.comments} 评论',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
                ),
              ),
              const Spacer(),
              _ActButton(
                icon: bookmarked ? Icons.bookmark : Icons.bookmark_border,
                label: '',
                color: bookmarked ? AppColors.accentPurple : Theme.of(context).colorScheme.onSurfaceVariant,
                onTap: () async {
                  await provider.posts.toggleBookmark(post.id);
                  final err = provider.posts.takeActionError();
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
              ),
              const SizedBox(width: 10),
              _ActButton(
                icon: Icons.ios_share,
                label: '',
                onTap: () {},
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }
}

/// 配图：1 张通栏、2 张并排、3 张左大右小、更多则网格
class _PhotoGrid extends StatelessWidget {
  final List<String> images;

  const _PhotoGrid({required this.images});

  Widget _pic(String path, {double radius = 14}) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: AppImage(path: path, fit: BoxFit.cover),
      );

  @override
  Widget build(BuildContext context) {
    if (images.length == 1) {
      return AdaptivePhoto(
        path: images.first,
        radius: 14,
        fit: BoxFit.cover,
        maxHeight: 460,
      );
    }
    if (images.length == 2) {
      return SizedBox(
        height: 168,
        child: Row(
          children: [
            Expanded(child: _pic(images[0])),
            const SizedBox(width: 6),
            Expanded(child: _pic(images[1])),
          ],
        ),
      );
    }
    if (images.length == 3) {
      return SizedBox(
        height: 190,
        child: Row(
          children: [
            Expanded(flex: 5, child: _pic(images[0])),
            const SizedBox(width: 6),
            Expanded(
              flex: 4,
              child: Column(
                children: [
                  Expanded(child: _pic(images[1])),
                  const SizedBox(height: 6),
                  Expanded(child: _pic(images[2])),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: images.take(4).map((e) => _pic(e)).toList(),
    );
  }
}

/// 视频卡：封面 + 播放键 + 标题与数据
class _FeedVideoCard extends StatelessWidget {
  final VideoItem video;
  final VoidCallback onTap;

  const _FeedVideoCard({required this.video, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14D98A90),
            blurRadius: 14,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipOval(
                child: AppImage(path: video.authorAvatar, width: 34, height: 34),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  video.authorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Text(
                video.duration,
                style: const TextStyle(fontSize: 11, color: AppColors.textHint),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: onTap,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: Stack(
                children: [
                  AdaptivePhoto(
                    path: effectiveVideoCover(
                      coverAsset: video.coverAsset,
                      url: video.url,
                    ),
                    fit: BoxFit.cover,
                    maxHeight: 320,
                    initialAspectRatio:
                        video.aspectRatio.clamp(0.75, 16 / 9).toDouble(),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0x8A000000)],
                          stops: [0.5, 1],
                        ),
                      ),
                    ),
                  ),
                  const Center(
                    child: _PlayBadge(),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 10,
                    child: Text(
                      video.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        height: 1.35,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.play_circle_outline,
                  size: 15, color: AppColors.textHint),
              const SizedBox(width: 4),
              Text(
                video.playsText,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textHint),
              ),
              const SizedBox(width: 12),
              Icon(
                provider.videos.isLiked(video.id)
                    ? Icons.favorite
                    : Icons.favorite_border,
                size: 15,
                color: provider.videos.isLiked(video.id)
                    ? const Color(0xFFF2635F)
                    : AppColors.textHint,
              ),
              const SizedBox(width: 4),
              Text(
                '${provider.videos.likeCountOf(video)}',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textHint),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayBadge extends StatelessWidget {
  const _PlayBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: const BoxDecoration(
        color: Color(0xE6FFFFFF),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 4)),
        ],
      ),
      child: const Icon(Icons.play_arrow_rounded,
          size: 28, color: Color(0xFFE5636E)),
    );
  }
}

class _ActButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  const _ActButton({
    required this.icon,
    required this.label,
    this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18,
              color: color ?? Theme.of(context).colorScheme.onSurfaceVariant),
          if (label.isNotEmpty) ...[
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}
