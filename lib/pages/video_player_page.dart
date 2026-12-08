import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/video_resume.dart';
import '../main.dart';
import '../models/video_item.dart';
import '../services/video_share.dart';
import '../theme/app_colors.dart';
import '../utils/video_url.dart';
import '../widgets/video_comments_sheet.dart';
import 'user_profile_page.dart';
import '../services/native_bridge.dart';
import '../widgets/app_image.dart';

/// 全屏直链播放页。
///
/// 只接受直链（mp4 / m3u8 等）；网页地址不会走到这里，
/// 由调用方直接交给系统浏览器。
///
/// 已落地：
/// - 续播记忆（本地记下位置，下次接着播，看完清零）
/// - 投稿字幕按时段叠在画面底部
/// - 投稿水印按设定位置叠在画面上
/// - 单击显隐控制条 / 双击暂停播放 / 长按 1.5 倍速

class VideoPlayerPage extends StatefulWidget {
  final VideoItem video;

  /// 一进来就弹出评论区（视频流里点「评论」时用），视频同时自动播放
  final bool startWithComments;

  const VideoPlayerPage({
    super.key,
    required this.video,
    this.startWithComments = false,
  });

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _error;

  /// 播放计数只报一次，重试/切集也不重复加
  bool _counted = false;

  /// 初始化看门狗：网络卡住时别让转圈一直转下去
  Timer? _watchdog;
  static const Duration _initTimeout = Duration(seconds: 20);

  /// 控制条是否显隐（单击画面切换）
  bool _showControls = true;

  /// 投稿时写死的倍速，长按倍速松开后回到这个值
  late final double _baseSpeed;

  @override
  void initState() {
    super.initState();
    _baseSpeed = widget.video.speed == 0 ? 1.0 : widget.video.speed;
    _init();
  }

  Future<void> _init() async {
    final uri = Uri.tryParse(widget.video.url.trim());
    if (uri == null || !uri.hasScheme) {
      setState(() {
        _loading = false;
        _error = '这条视频的地址不完整，没法在 App 里播';
      });
      return;
    }

    final controller = VideoPlayerController.networkUrl(uri);
    _controller = controller;
    controller.addListener(_onTick);

    _watchdog?.cancel();
    _watchdog = Timer(_initTimeout, () {
      if (!mounted || !_loading) return;
      setState(() {
        _loading = false;
        _error = '视频加载超过 20 秒还没出画面。可能是网络太慢，或者这个文件太大，换 Wi-Fi 再试一次。';
      });
    });

    try {
      await controller.initialize();
      _watchdog?.cancel();
      if (!mounted) return;

      // 续播：上次看到哪接着播
      final resume = await VideoResume.load(widget.video.id);
      if (resume != null && controller.value.duration > Duration.zero) {
        if (resume < controller.value.duration) {
          await controller.seekTo(resume);
        }
      }

      await controller.setPlaybackSpeed(_baseSpeed);
      await controller.play();
      // 浏览器可能拦带声自动播放：退回静音再播，别让用户以为「点开是死的」
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted || _controller != controller) return;
      if (!controller.value.isPlaying) {
        await controller.setVolume(0);
        await controller.play();
      }
      setState(() => _loading = false);
      if (widget.startWithComments) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openComments();
        });
      }
    } catch (_) {
      _watchdog?.cancel();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '这条视频暂时放不出来，可能是地址失效或者格式不支持';
      });
    }
  }

  /// 手动重来一次：把旧 controller 丢掉，重新拉流
  Future<void> _retry() async {
    _watchdog?.cancel();
    final old = _controller;
    _controller = null;
    if (old != null) {
      old.removeListener(_onTick);
      try {
        await old.dispose();
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _error = null;
      _loading = true;
    });
    await _init();
  }

  void _onTick() {
    if (!mounted) return;
    final c = _controller;
    if (!_counted && c != null && c.value.isInitialized && c.value.isPlaying && c.value.position > const Duration(milliseconds: 300)) {
      _counted = true;
      final store = ListenableProvider.of(context).videos;
      store.countPlay(widget.video.id);
    }
    if (c != null && c.value.isInitialized) {
      // 快播到结尾就清掉续播位置，下次从头来
      final dur = c.value.duration;
      final pos = c.value.position;
      if (dur > const Duration(seconds: 2) &&
          pos >= dur - const Duration(seconds: 1)) {
        VideoResume.clear(widget.video.id);
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    _watchdog?.cancel();
    final c = _controller;
    if (c != null && c.value.isInitialized) {
      final dur = c.value.duration;
      final pos = c.value.position;
      // 没看完就记下位置；看完不记
      if (!(dur > const Duration(seconds: 2) &&
          pos >= dur - const Duration(seconds: 1))) {
        VideoResume.save(widget.video.id, pos);
      }
    }
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Alignment _watermarkAlign(WatermarkPosition p) {
    switch (p) {
      case WatermarkPosition.topLeft:
        return Alignment.topLeft;
      case WatermarkPosition.topRight:
        return Alignment.topRight;
      case WatermarkPosition.bottomLeft:
        return Alignment.bottomLeft;
      case WatermarkPosition.bottomRight:
        return Alignment.bottomRight;
      case WatermarkPosition.center:
        return Alignment.center;
    }
  }

  VideoSubtitle? _visibleSubtitle(double seconds) {
    VideoSubtitle? hit;
    for (final s in widget.video.subtitles) {
      if (s.visibleAt(seconds)) hit = s;
    }
    return hit;
  }

  /// 封面/首帧（用于横屏视频的模糊背景）
  Widget _coverWidget(BoxFit fit) {
    if (widget.video.coverAsset.trim().isNotEmpty) {
      return AppImage(path: widget.video.coverAsset, fit: fit);
    }
    final poster = videoPosterUrlOf(widget.video.url);
    if (poster != null) {
      return Image.network(
        poster,
        fit: fit,
        filterQuality: FilterQuality.low,
        gaplessPlayback: true,
        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
      );
    }
    return const SizedBox.shrink();
  }

  void _togglePlayPause() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      c.pause();
    } else {
      if (c.value.position >= c.value.duration) c.seekTo(Duration.zero);
      c.play();
    }
  }

  void _openComments() {
    // 看评论时视频不用停，边看边播
    final c = _controller;
    if (c != null && c.value.isInitialized && !c.value.isPlaying) {
      if (c.value.position >= c.value.duration) c.seekTo(Duration.zero);
      c.play();
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => VideoCommentsSheet(video: widget.video),
    ).then((_) {
      if (!mounted) return;
      setState(() {});
      final cc = _controller;
      if (cc != null && cc.value.isInitialized && !cc.value.isPlaying) {
        cc.play();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final videos = provider.videos;
    final liked = videos.isLiked(widget.video.id);
    final bookmarked = videos.isBookmarked(widget.video.id);
    final likeCount = videos.likeCountOf(widget.video);
    final loadedComments =
        provider.comments.countForPost('video:${widget.video.id}');
    final commentCount =
        loadedComments > 0 ? loadedComments : widget.video.commentCount;
    final c = _controller;
    final inited = c != null && c.value.isInitialized;

    double seconds = 0;
    VideoSubtitle? subtitle;
    if (inited) {
      seconds = c!.value.position.inMilliseconds / 1000.0;
      subtitle = _visibleSubtitle(seconds);
    }

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _showControls = !_showControls),
          onDoubleTap: _togglePlayPause,
          onLongPressStart: inited
              ? (_) => c!.setPlaybackSpeed(1.5)
              : null,
          onLongPressEnd: inited
              ? (_) => c!.setPlaybackSpeed(_baseSpeed)
              : null,
          child: Stack(
            children: [
              Stack(
                fit: StackFit.expand,
                children: [
                  // 横屏/方形视频：模糊封面垫底，黑边不突兀
                  if (inited && c!.value.aspectRatio >= 0.85)
                    Positioned.fill(
                      child: ImageFiltered(
                        imageFilter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                        child: _coverWidget(BoxFit.cover),
                      ),
                    ),
                  Center(
                child: inited
                    ? AspectRatio(
                        aspectRatio: c!.value.aspectRatio <= 0
                            ? 16 / 9
                            : c!.value.aspectRatio,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            VideoPlayer(c!),

                            // 投稿水印：按设定位置叠在画面上
                            if (widget.video.watermarkText.trim().isNotEmpty)
                              Align(
                                alignment: _watermarkAlign(
                                    widget.video.watermarkPosition),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Text(
                                    widget.video.watermarkText,
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                          alpha: widget.video.watermarkOpacity),
                                      fontSize: widget.video.watermarkSize,
                                      shadows: const [
                                        Shadow(
                                          blurRadius: 3,
                                          color: Colors.black54,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                            // 投稿字幕：按时段显示在画面底部上方
                            if (subtitle != null)
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 22,
                                child: Center(
                                  child: Text(
                                    subtitle.text,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      shadows: [
                                        Shadow(
                                          blurRadius: 4,
                                          color: Colors.black87,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      )
                    // 还没初始化完就先铺封面，点开立刻有画面，不要先黑屏转圈
                    : AspectRatio(
                        aspectRatio: widget.video.aspectRatio,
                        child: AppImage(path: widget.video.coverAsset, fit: BoxFit.contain),
                      ),
                  ),
                ],
              ),

              // 首帧封面：等解码的这两三秒先给一张图，不再是纯黑屏
              if (!inited && widget.video.url.trim().isNotEmpty)
                if (videoPosterUrlOf(widget.video.url) != null)
                  Positioned.fill(
                    child: Image.network(
                      videoPosterUrlOf(widget.video.url)!,
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.low,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ),

              if (_loading)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 34,
                        height: 34,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          valueColor: AlwaysStoppedAnimation(Colors.white70),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '正在加载…大文件走 Wi-Fi 会快一点',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .62),
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),

              if (_error != null)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.videocam_off_outlined,
                            color: Colors.white54, size: 42),
                        const SizedBox(height: 14),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 14, height: 1.7),
                        ),
                        const SizedBox(height: 18),
                        FilledButton(
                          onPressed: _retry,
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black87,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 22, vertical: 10),
                          ),
                          child: const Text('重新加载'),
                        ),
                        TextButton(
                          onPressed: () => NativeBridge.openUrl(widget.video.url),
                          child: const Text('用浏览器打开',
                              style: TextStyle(color: Colors.white70)),
                        ),
                      ],
                    ),
                  ),
                ),

              // 顶部标题（单击画面可隐藏）
              if (inited && _showControls)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(4, 4, 12, 20),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xB3000000), Color(0x00000000)],
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(Icons.arrow_back_ios_new_rounded,
                              color: Colors.white, size: 20),
                        ),
                        Expanded(
                          child: Text(
                            widget.video.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

              // 左下作者：点头像/昵称进 TA 的主页
              if (inited && _showControls)
                Positioned(
                  left: 12,
                  bottom: 74,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => UserProfilePage(
                          authorId: widget.video.authorId,
                          authorName: widget.video.authorName,
                          avatar: widget.video.authorAvatar,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ClipOval(
                          child: widget.video.authorAvatar.trim().isEmpty
                              ? Container(
                                  width: 34,
                                  height: 34,
                                  color: Colors.white24,
                                  alignment: Alignment.center,
                                  child: Text(
                                    widget.video.authorName.isNotEmpty
                                        ? widget.video.authorName.substring(0, 1)
                                        : 'S',
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700),
                                  ),
                                )
                              : AppImage(
                                  path: widget.video.authorAvatar,
                                  width: 34,
                                  height: 34,
                                ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '@${widget.video.authorName}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                shadows: [
                                  Shadow(blurRadius: 3, color: Colors.black54)
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              '看 TA 的主页',
                              style: TextStyle(
                                color: Colors.white60,
                                fontSize: 10.5,
                                shadows: [
                                  Shadow(blurRadius: 3, color: Colors.black54)
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

              // 右侧互动条：点赞 / 评论 / 收藏 / 分享
              if (inited && _showControls)
                Positioned(
                  right: 6,
                  bottom: 78,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _ActButton(
                        icon: liked ? Icons.favorite : Icons.favorite_border,
                        color: liked ? const Color(0xFFFF4D67) : Colors.white,
                        label: '$likeCount',
                        onTap: () async {
                          final on = await videos.toggleLike(widget.video.id);
                          final err = videos.lastError;
                          if (!mounted) return;
                          if (err != null && err.isNotEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(err)),
                            );
                          } else if (on) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('已点赞'),
                                  duration: Duration(seconds: 1)),
                            );
                          }
                        },
                      ),
                      const SizedBox(height: 18),
                      _ActButton(
                        icon: Icons.chat_bubble_outline,
                        label: '$commentCount',
                        onTap: _openComments,
                      ),
                      const SizedBox(height: 18),
                      _ActButton(
                        icon: bookmarked ? Icons.star : Icons.star_border,
                        color: bookmarked ? AppColors.gold : Colors.white,
                        label: '收藏',
                        onTap: () async {
                          final on = await videos.toggleBookmark(widget.video.id);
                          final err = videos.lastError;
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(err != null && err.isNotEmpty
                                  ? err
                                  : (on ? '已收藏' : '已取消收藏')),
                              duration: const Duration(seconds: 1),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      _ActButton(
                        icon: Icons.ios_share,
                        label: '分享',
                        onTap: () => shareVideo(context, widget.video),
                      ),
                    ],
                  ),
                ),

              // 暂停时中央播放键
              if (inited && !c!.value.isPlaying)
                Center(
                  child: GestureDetector(
                    onTap: _togglePlayPause,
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
                ),

              // 底部时长条：常驻可见，可拖动定位；点画面只控制其余按钮显隐
              if (inited)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: EdgeInsets.fromLTRB(8, _showControls ? 22 : 14, 12, 6),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xCC000000), Color(0x00000000)],
                      ),
                    ),
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: c!,
                      builder: (_, value, __) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              if (_showControls)
                                IconButton(
                                  onPressed: _togglePlayPause,
                                  icon: Icon(
                                    value.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    color: Colors.white,
                                    size: 28,
                                  ),
                                )
                              else
                                const SizedBox(width: 4),
                              Expanded(
                                child: VideoProgressIndicator(
                                  c!,
                                  allowScrubbing: true,
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  colors: const VideoProgressColors(
                                    playedColor: Color(0xFFE5636E),
                                    bufferedColor: Color(0x55FFFFFF),
                                    backgroundColor: Color(0x33FFFFFF),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                '${_fmt(value.position)} / ${_fmt(value.duration)}',
                                style: const TextStyle(
                                    color: Colors.white70, fontSize: 11.5),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 播放页右侧互动按钮：图标 + 文案，半透明黑底
class _ActButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActButton({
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
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.32),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              shadows: [Shadow(blurRadius: 3, color: Colors.black54)],
            ),
          ),
        ],
      ),
    );
  }
}
