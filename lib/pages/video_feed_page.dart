import 'package:flutter/material.dart';

import '../data/comment_store.dart';
import '../data/follow_store.dart';
import '../main.dart';
import '../models/comment.dart';
import '../models/video_item.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../utils/video_url.dart';
import '../widgets/app_image.dart';
import 'video_player_page.dart';

/// 沉浸式视频流（小红书式）。
///
/// - 黑底全屏，上下滑动连续刷，滑到底自动循环
/// - 右侧竖排：作者 + 关注、点赞、评论、收藏、分享
/// - 左下：作者、标题、话题、简介
/// - 画面按投稿时设置的水印 / 字幕 / 画幅渲染
/// - 点击画面中央播放按钮，走外链播放
class VideoFeedPage extends StatefulWidget {
  final List<VideoItem> videos;
  final int initialIndex;
  final bool showTabs;

  const VideoFeedPage({
    super.key,
    required this.videos,
    this.initialIndex = 0,
    this.showTabs = true,
  });

  @override
  State<VideoFeedPage> createState() => _VideoFeedPageState();
}

class _VideoFeedPageState extends State<VideoFeedPage> {
  late PageController _controller;
  late int _index;
  bool _followTab = false;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex;
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<VideoItem> _source() {
    final provider = ListenableProvider.of(context);
    if (_followTab) {
      final follow = provider.follow;
      return follow.videosOf(provider.videos.items);
    }
    return provider.videos.items;
  }

  void _switchTab(bool follow) {
    if (_followTab == follow) return;
    setState(() {
      _followTab = follow;
      _index = 0;
    });
    if (_controller.hasClients) _controller.jumpToPage(0);
  }

  @override
  Widget build(BuildContext context) {
    final list = _source();

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (list.isEmpty)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.videocam_off_outlined,
                      color: Colors.white38, size: 42),
                  const SizedBox(height: 10),
                  Text(
                    _followTab ? '还没关注任何人\n去社区点开视频，点右侧头像关注' : '还没有视频',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: () => _switchTab(false),
                    child: const Text('去推荐看看',
                        style: TextStyle(color: AppColors.primarySoft)),
                  ),
                ],
              ),
            )
          else
            PageView.builder(
              controller: _controller,
              scrollDirection: Axis.vertical,
              // 伪无限：滑到底自动回到前面继续刷
              itemCount: null,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) {
                final video = list[i % list.length];
                return _VideoSlide(
                  video: video,
                  active: i == _index,
                  onOpenComments: () => _openComments(video),
                  onFollowChanged: () => setState(() {}),
                );
              },
            ),

          // 顶部：标题 + 推荐/关注 切换
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back_ios_new,
                        color: Colors.white, size: 20),
                  ),
                  const Spacer(),
                  if (widget.showTabs) ...[
                    _TopTab(
                      label: '推荐',
                      active: !_followTab,
                      onTap: () => _switchTab(false),
                    ),
                    const SizedBox(width: 18),
                    _TopTab(
                      label: '关注',
                      active: _followTab,
                      onTap: () => _switchTab(true),
                    ),
                  ],
                  const Spacer(),
                  const SizedBox(width: 44),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openComments(VideoItem video) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CommentSheet(video: video),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }
}

class _TopTab extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TopTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              color: active ? Colors.white : Colors.white60,
              fontSize: active ? 16 : 15,
              fontWeight: active ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            width: active ? 18 : 0,
            height: 2.5,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }
}

/// 一屏视频
class _VideoSlide extends StatelessWidget {
  final VideoItem video;
  final bool active;
  final VoidCallback onOpenComments;
  final VoidCallback onFollowChanged;

  const _VideoSlide({
    required this.video,
    required this.active,
    required this.onOpenComments,
    required this.onFollowChanged,
  });

  Alignment _watermarkAlignment() {
    switch (video.watermarkPosition) {
      case WatermarkPosition.topLeft:
        return Alignment.topLeft;
      case WatermarkPosition.topRight:
        return Alignment.topRight;
      case WatermarkPosition.bottomRight:
        return Alignment.bottomRight;
      case WatermarkPosition.center:
        return Alignment.center;
      case WatermarkPosition.bottomLeft:
        return Alignment.bottomLeft;
    }
  }

  Future<void> _play(BuildContext context) async {
    final videos = ListenableProvider.of(context).videos;
    final url = videos.playUrl(video);

    // 直链就在 App 内播，页面地址才交给浏览器
    if (VideoUrl.isPlayable(url)) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => VideoPlayerPage(video: video)),
      );
      return;
    }

    final ok = await NativeBridge.openUrl(url);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '正在外部打开播放' : '暂时打不开链接，请稍后再试')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final videos = provider.videos;
    final follow = provider.follow;
    final liked = videos.isLiked(video.id) || video.liked;
    final bookmarked = videos.isBookmarked(video.id) || video.bookmarked;
    final following = follow.isFollowing(video.authorId, video.authorName);
    final commentCount = provider.comments.countForPost('video:${video.id}') +
        video.commentCount;

    return GestureDetector(
      onTap: () => _play(context),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 画面（无播放器时用封面占位，保持 9:16 构图）
          AppImage(path: video.coverAsset, fit: BoxFit.cover),

          // 上下压暗，保证文字可读
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x99000000),
                  Color(0x11000000),
                  Color(0x11000000),
                  Color(0xCC000000),
                ],
                stops: [0, 0.28, 0.55, 1],
              ),
            ),
          ),

          // 中央播放
          Center(
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.35),
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24),
              ),
              child: const Icon(Icons.play_arrow_rounded,
                  color: Colors.white, size: 38),
            ),
          ),

          // 文字水印
          if (video.watermarkText.trim().isNotEmpty)
            Align(
              alignment: _watermarkAlignment(),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 70, 18, 150),
                child: Opacity(
                  opacity: video.watermarkOpacity.clamp(0.1, 1.0),
                  child: Text(
                    video.watermarkText,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: video.watermarkSize,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.6,
                      shadows: const [
                        Shadow(color: Colors.black54, blurRadius: 4),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // 字幕（取第一条，最多两行）
          if (video.subtitles.isNotEmpty)
            Positioned(
              left: 16,
              right: 88,
              bottom: 210,
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    video.subtitles.first.text,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 15,
                      height: 1.35,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),

          // 左下文案
          Positioned(
            left: 16,
            right: 88,
            bottom: 44,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Text(
                      '@${video.authorName}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (following)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text('已关注',
                            style:
                                TextStyle(color: Colors.white, fontSize: 10)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  video.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    height: 1.35,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (video.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    video.description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white70, fontSize: 13, height: 1.35),
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        video.topicTag,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 11.5),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${video.playsText} 播放 · ${video.quality}',
                      style: const TextStyle(
                          color: Colors.white60, fontSize: 11.5),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // 右侧互动栏
          Positioned(
            right: 8,
            bottom: 52,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 作者头像 + 关注
                SizedBox(
                  height: 66,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.topCenter,
                    children: [
                      CircleAvatar(
                        radius: 25,
                        backgroundColor: Colors.white24,
                        child: Text(
                          video.authorName.isNotEmpty
                              ? video.authorName.substring(0, 1)
                              : 'S',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                      Positioned(
                        bottom: -8,
                        child: GestureDetector(
                          onTap: () async {
                            await follow.toggle(
                              authorId: video.authorId,
                              authorName: video.authorName,
                            );
                            onFollowChanged();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                      following ? '已取消关注' : '已关注 ${video.authorName}'),
                                  duration: const Duration(seconds: 1),
                                ),
                              );
                            }
                          },
                          child: Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              color: following ? Colors.white24 : AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              following ? Icons.check : Icons.add,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _ActItem(
                  icon: liked ? Icons.favorite : Icons.favorite_border,
                  color: liked ? const Color(0xFFFF4D67) : Colors.white,
                  label: '${videos.likeCountOf(video)}',
                  onTap: () async {
                    await videos.toggleLike(video.id);
                  },
                ),
                const SizedBox(height: 16),
                _ActItem(
                  icon: Icons.chat_bubble_outline,
                  label: '$commentCount',
                  onTap: onOpenComments,
                ),
                const SizedBox(height: 16),
                _ActItem(
                  icon: bookmarked ? Icons.star : Icons.star_border,
                  color: bookmarked ? AppColors.gold : Colors.white,
                  label: '收藏',
                  onTap: () async {
                    final on = await videos.toggleBookmark(video.id);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(on ? '已收藏' : '已取消收藏'),
                            duration: const Duration(seconds: 1)),
                      );
                    }
                  },
                ),
                const SizedBox(height: 16),
                _ActItem(
                  icon: Icons.ios_share,
                  label: '分享',
                  onTap: () => _play(context),
                ),
              ],
            ),
          ),

          // 底部进度条
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SizedBox(
              height: 2,
              child: Row(
                children: [
                  Expanded(
                    flex: 32,
                    child: Container(color: Colors.white.withValues(alpha: 0.85)),
                  ),
                  Expanded(
                    flex: 68,
                    child: Container(color: Colors.white24),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 30),
          const SizedBox(height: 3),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              shadows: [Shadow(color: Colors.black45, blurRadius: 3)],
            ),
          ),
        ],
      ),
    );
  }
}

/// 视频评论面板（复用社区评论仓库，用 video:<id> 作为归属键）
class _CommentSheet extends StatefulWidget {
  final VideoItem video;

  const _CommentSheet({required this.video});

  @override
  State<_CommentSheet> createState() => _CommentSheetState();
}

class _CommentSheetState extends State<_CommentSheet> {
  final _controller = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    final provider = ListenableProvider.of(context);
    setState(() => _sending = true);
    try {
      await provider.comments.addComment(
        postId: 'video:${widget.video.id}',
        authorName: provider.user.nickname.isEmpty
            ? 'Swifties'
            : provider.user.nickname,
        content: text,
      );
      _controller.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('发送失败：$e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final CommentStore store = provider.comments;
    final list = store.rootComments('video:${widget.video.id}');

    return Container(
      height: MediaQuery.of(context).size.height * 0.62,
      decoration: const BoxDecoration(
        color: Color(0xFF1C161A),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 36,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              '${list.length} 条评论',
              style: const TextStyle(
                  color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          const Divider(height: 1, color: Colors.white12),
          Expanded(
            child: list.isEmpty
                ? const Center(
                    child: Text('还没有评论，来说两句',
                        style: TextStyle(color: Colors.white38, fontSize: 13)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(14),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, i) {
                      final Comment c = list[i];
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: Colors.white24,
                            child: Text(
                              c.authorName.isNotEmpty
                                  ? c.authorName.substring(0, 1)
                                  : 'S',
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 12),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c.authorName,
                                    style: const TextStyle(
                                        color: Colors.white70, fontSize: 12)),
                                const SizedBox(height: 3),
                                Text(c.content,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 14)),
                                const SizedBox(height: 3),
                                Text(c.timeText,
                                    style: const TextStyle(
                                        color: Colors.white38, fontSize: 11)),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: '说点什么…',
                        hintStyle: const TextStyle(color: Colors.white38),
                        filled: true,
                        fillColor: Colors.white10,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send, color: AppColors.primarySoft),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
