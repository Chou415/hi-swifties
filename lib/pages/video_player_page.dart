import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/video_resume.dart';
import '../models/video_item.dart';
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

  const VideoPlayerPage({super.key, required this.video});

  @override
  State<VideoPlayerPage> createState() => _VideoPlayerPageState();
}

class _VideoPlayerPageState extends State<VideoPlayerPage> {
  VideoPlayerController? _controller;
  bool _loading = true;
  String? _error;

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

    try {
      await controller.initialize();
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
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '这条视频暂时放不出来，可能是地址失效或者格式不支持';
      });
    }
  }

  void _onTick() {
    if (!mounted) return;
    final c = _controller;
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

  @override
  Widget build(BuildContext context) {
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
                        aspectRatio: widget.video.ratio == '16:9'
                            ? 16 / 9
                            : widget.video.ratio == '1:1'
                                ? 1
                                : 9 / 16,
                        child: AppImage(path: widget.video.coverAsset, fit: BoxFit.contain),
                      ),
              ),

              if (_loading)
                const Center(
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      valueColor: AlwaysStoppedAnimation(Colors.white70),
                    ),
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
                        TextButton(
                          onPressed: () => NativeBridge.openUrl(widget.video.url),
                          child: const Text('用浏览器打开',
                              style: TextStyle(color: Colors.white)),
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

              // 底部控制条（单击画面可隐藏）
              if (inited && _showControls)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 26, 12, 10),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xCC000000), Color(0x00000000)],
                      ),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: _togglePlayPause,
                          icon: Icon(
                            c!.value.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        Expanded(
                          child: VideoProgressIndicator(
                            c!,
                            allowScrubbing: true,
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            colors: const VideoProgressColors(
                              playedColor: Color(0xFFE5636E),
                              bufferedColor: Color(0x55FFFFFF),
                              backgroundColor: Color(0x33FFFFFF),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${_fmt(c!.value.position)} / ${_fmt(c!.value.duration)}',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 11.5),
                        ),
                      ],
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
