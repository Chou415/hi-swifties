import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/follow_store.dart';
import '../main.dart';
import '../models/video_item.dart';
import '../services/native_bridge.dart';
import '../services/video_share.dart';
import '../theme/app_colors.dart';
import '../utils/video_url.dart';
import '../widgets/app_image.dart';
import '../widgets/video_comments_sheet.dart';
import 'user_profile_page.dart';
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

  /// 点评论：能内播的视频直接进播放页、自动开播并弹出评论区；
  /// 外链视频（B 站等）还是只弹评论面板。
  void _openComments(VideoItem video) {
    final videos = ListenableProvider.of(context).videos;
    final url = videos.playUrl(video);
    if (VideoUrl.isPlayable(url)) {
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => VideoPlayerPage(
            video: video,
            startWithComments: true,
          ),
        ),
      ).then((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => VideoCommentsSheet(video: video),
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

String _mmss(Duration d) {
  final total = d.inSeconds;
  final m = total ~/ 60;
  final sec = total % 60;
  return '$m:${sec.toString().padLeft(2, '0')}';
}

/// 一屏视频：滚到这一屏就自动播放，点画面暂停/继续
class _VideoSlide extends StatefulWidget {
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

  @override
  State<_VideoSlide> createState() => _VideoSlideState();
}

class _VideoSlideState extends State<_VideoSlide> {
  VideoPlayerController? _c;
  bool _ready = false;
  bool _playing = false;
  bool _failed = false;
  bool _muted = false;
  bool _counted = false;

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _boot());
    }
  }

  @override
  void didUpdateWidget(covariant _VideoSlide old) {
    super.didUpdateWidget(old);
    if (old.video.id != widget.video.id || old.active != widget.active) {
      if (widget.active) {
        _boot();
      } else {
        _stop();
      }
    }
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  /// 进屏就开播；浏览器拦自动播放时退回静音再播，并给用户留一个开声音的入口
  Future<void> _boot() async {
    await _stop();
    if (!mounted || !widget.active) return;
    final url = ListenableProvider.of(context).videos.playUrl(widget.video);
    if (!VideoUrl.isPlayable(url)) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    final c = VideoPlayerController.networkUrl(Uri.parse(url.trim()));
    _c = c;
    try {
      await c.initialize();
      if (!mounted || _c != c) {
        await c.dispose();
        return;
      }
      await c.setLooping(true);
      setState(() => _ready = true);
      await c.play();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted || _c != c) return;
      if (!c.value.isPlaying) {
        await c.setVolume(0);
        await c.play();
        if (mounted && _c == c) setState(() => _muted = true);
      }
      if (!_counted && (c.value.isPlaying || _muted)) {
        _counted = true;
        ListenableProvider.of(context).videos.countPlay(widget.video.id);
      }
    } catch (_) {
      if (mounted && _c == c) setState(() => _failed = true);
    }
  }

  Future<void> _stop() async {
    final c = _c;
    _c = null;
    if (c != null) {
      try {
        await c.pause();
      } catch (_) {}
      await c.dispose();
    }
    if (mounted) {
      setState(() {
        _ready = false;
        _playing = false;
      });
    }
  }

  void _toggle() {
    final c = _c;
    if (c == null || !_ready) {
      if (_failed) _openFull();
      return;
    }
    if (c.value.isPlaying) {
      c.pause();
    } else {
      c.play();
    }
    setState(() => _playing = c.value.isPlaying);
  }

  Future<void> _openFull() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => VideoPlayerPage(video: widget.video)),
    );
  }

  Alignment _watermarkAlignment() {
    switch (widget.video.watermarkPosition) {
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
    final url = videos.playUrl(widget.video);

    // 直链就在 App 内播，页面地址才交给浏览器
    if (VideoUrl.isPlayable(url)) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => VideoPlayerPage(video: widget.video)),
      );
      return;
    }

    final ok = await NativeBridge.openUrl(url);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(ok ? '正在外部打开播放' : '暂时打不开链接，请稍后再试')),
    );
  }

  /// 封面/首帧：优先投稿封面，其次服务端截帧，最后占位
  Widget _coverLayer(VideoItem video, BoxFit fit) {
    if (video.coverAsset.trim().isNotEmpty) {
      return AppImage(path: video.coverAsset, fit: fit);
    }
    final poster = videoPosterUrlOf(video.url);
    if (poster != null) {
      return Image.network(
        poster,
        fit: fit,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => AppImage(path: '', fit: fit),
      );
    }
    return AppImage(path: '', fit: fit);
  }

  /// 自适应画面：
  /// - 竖屏（9:16 等）：cover 铺满整屏，保持沉浸式；
  /// - 横屏/方形：模糊封面垫底 + 视频按真实比例完整居中，不裁掉两边内容；
  /// - 未初始化时按投稿画幅走同一套布局，避免先闪一下错误裁剪。
  Widget _buildMedia(VideoItem video) {
    final c = _c;
    final ready = _ready && c != null && c.value.isInitialized;
    final ar = ready && c.value.aspectRatio > 0
        ? c.value.aspectRatio
        : video.aspectRatio;
    final wide = ar >= 0.85;

    if (!ready) {
      if (!wide) {
        return Positioned.fill(child: _coverLayer(video, BoxFit.cover));
      }
      return Positioned.fill(
        child: Stack(
          fit: StackFit.expand,
          children: [
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: _coverLayer(video, BoxFit.cover),
            ),
            Center(
              child: AspectRatio(
                aspectRatio: ar,
                child: _coverLayer(video, BoxFit.contain),
              ),
            ),
          ],
        ),
      );
    }

    if (!wide) {
      return Positioned.fill(
        child: ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: c.value.size.width,
              height: c.value.size.height,
              child: VideoPlayer(c),
            ),
          ),
        ),
      );
    }

    return Positioned.fill(
      child: Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: _coverLayer(video, BoxFit.cover),
          ),
          Center(
            child: AspectRatio(
              aspectRatio: c.value.aspectRatio > 0 ? c.value.aspectRatio : ar,
              child: VideoPlayer(c),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final video = widget.video;
    final active = widget.active;
    final provider = ListenableProvider.of(context);
    final videos = provider.videos;
    final follow = provider.follow;
    final liked = videos.isLiked(video.id) || video.liked;
    final bookmarked = videos.isBookmarked(video.id) || video.bookmarked;
    final following = follow.isFollowing(video.authorId, video.authorName);
    final loadedComments =
        provider.comments.countForPost('video:${video.id}');
    // 本地还没拉过评论时用服务端下发的总数，避免显示 0
    final commentCount =
        loadedComments > 0 ? loadedComments : video.commentCount;

    return GestureDetector(
      onTap: _toggle,
      onDoubleTap: _openFull,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 画面：竖屏铺满裁剪；横屏/方形完整显示，模糊封面垫底
          _buildMedia(video),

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

          // 中央播放键：只在暂停时出现，播放中不挡画面
          if (_ready && _c != null)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: _c!,
              builder: (_, value, __) {
                if (value.isPlaying) return const SizedBox.shrink();
                return Center(
                  child: GestureDetector(
                    onTap: _toggle,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.4),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white24),
                      ),
                      child: const Icon(Icons.play_arrow_rounded,
                          color: Colors.white, size: 38),
                    ),
                  ),
                );
              },
            )
          else if (!_failed)
            const Center(
              child: SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  color: Colors.white54,
                ),
              ),
            )
          else
            Center(
              child: GestureDetector(
                onTap: _openFull,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text('点这里全屏打开',
                      style: TextStyle(color: Colors.white, fontSize: 13)),
                ),
              ),
            ),

          // 静音提示：浏览器拦了自动播放时给个开声音入口
          if (_muted)
            Positioned(
              top: 78,
              right: 14,
              child: GestureDetector(
                onTap: () async {
                  await _c?.setVolume(1.0);
                  if (mounted) setState(() => _muted = false);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.volume_off_rounded,
                          color: Colors.white, size: 15),
                      SizedBox(width: 4),
                      Text('点开声音',
                          style:
                              TextStyle(color: Colors.white, fontSize: 11.5)),
                    ],
                  ),
                ),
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

          // 底部时长条（跟随播放进度，不用点开也能看到还剩多久）
          if (_ready && _c != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: _c!,
                builder: (_, value, __) {
                  final total = value.duration.inMilliseconds;
                  final done = value.position.inMilliseconds;
                  final p = total <= 0 ? 0.0 : (done / total).clamp(0.0, 1.0);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 12, bottom: 3),
                        child: Text(
                          '${_mmss(value.position)} / ${_mmss(value.duration)}',
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            shadows: [Shadow(color: Colors.black54, blurRadius: 3)],
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 2.5,
                        child: LinearProgressIndicator(
                          value: p,
                          backgroundColor: Colors.white24,
                          valueColor:
                              const AlwaysStoppedAnimation(AppColors.primary),
                        ),
                      ),
                    ],
                  );
                },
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
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => UserProfilePage(
                              authorId: video.authorId,
                              authorName: video.authorName,
                              avatar: video.authorAvatar,
                            ),
                          ),
                        ),
                        child: ClipOval(
                          child: video.authorAvatar.trim().isEmpty
                              ? CircleAvatar(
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
                                )
                              : AppImage(
                                  path: video.authorAvatar,
                                  width: 50,
                                  height: 50,
                                ),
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
                            widget.onFollowChanged();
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
                  onTap: widget.onOpenComments,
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
                  onTap: () => shareVideo(context, video),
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
