import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../theme/app_colors.dart';

/// 生日开屏动画 · 应用内演示页
/// 播放 7.2s 生日开屏成片（午夜钟盘 → 蛋糕 → 蓝钻字 → 品牌 logo），可单指重播。
class SplashDemoPage extends StatefulWidget {
  const SplashDemoPage({super.key});

  @override
  State<SplashDemoPage> createState() => _SplashDemoPageState();
}

class _SplashDemoPageState extends State<SplashDemoPage> {
  VideoPlayerController? _ctl;
  bool _ready = false;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final c = VideoPlayerController.asset('assets/opening/birthday-opening.mp4');
    _ctl = c;
    await c.initialize();
    await c.setLooping(false);
    c.addListener(_onTick);
    if (!mounted) return;
    setState(() => _ready = true);
    await c.play();
  }

  void _onTick() {
    final c = _ctl;
    if (c == null || !c.value.isInitialized) return;
    final playing = c.value.isPlaying;
    if (playing != _playing && mounted) setState(() => _playing = playing);
  }

  Future<void> _replay() async {
    final c = _ctl;
    if (c == null) return;
    await c.seekTo(Duration.zero);
    await c.play();
  }

  @override
  void dispose() {
    _ctl?.removeListener(_onTick);
    _ctl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF080C18),
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                ),
                const SizedBox(width: 4),
                const Text(
                  '生日开屏动画',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                Text(
                  '7.2s · 1080×1920',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 12),
                ),
                const SizedBox(width: 16),
              ],
            ),
            Expanded(
              child: Center(
                child: _ready
                    ? GestureDetector(
                        onTap: () {
                          final c = _ctl!;
                          c.value.isPlaying ? c.pause() : c.play();
                        },
                        child: AspectRatio(
                          aspectRatio: _ctl!.value.aspectRatio,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              VideoPlayer(_ctl!),
                              if (!_playing)
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.play_arrow_rounded,
                                      color: Colors.white, size: 34),
                                ),
                            ],
                          ),
                        ),
                      )
                    : const CircularProgressIndicator(color: Colors.white24),
              ),
            ),
            Container(
              margin: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '午夜钟盘 · 指针落成蜡烛 · 11 片专辑色蛋糕',
                    style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Taylor 12·13 生日限定开屏。点头部返回，点画面暂停 / 继续。',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.62),
                      fontSize: 12.5,
                      height: 1.6,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      FilledButton.icon(
                        onPressed: _ready ? _replay : null,
                        icon: const Icon(Icons.replay_rounded, size: 18),
                        label: const Text('再看一次'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                        ),
                      ),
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
}
