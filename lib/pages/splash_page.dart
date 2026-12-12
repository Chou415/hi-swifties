import 'dart:math' as math;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'auth_page.dart';

/// 启动页（两段式）：
/// 1. 生日限定窗口内（12/8–12/12）先播 7.2s 生日开屏视频，可跳过；
/// 2. 再播优化后的品牌 logo 开屏动画（最后一段），随后按登录态进 App。
/// 窗口外直接从品牌段开始。
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  /// 声波循环
  late final AnimationController _wave;

  /// 品牌段主时间轴：0 标题 → 0.5 手写浮现 → 1.5 光泽扫过 → 2.8 进 App
  late final AnimationController _seq;

  static const int _seqMs = 2800;

  /// 生日视频
  VideoPlayerController? _video;
  bool _videoReady = false;
  bool _videoPaused = false;

  /// 是否走生日段；品牌段是否已开始（防止视频结束/跳过重复触发）
  late final bool _showBirthday;
  bool _brandStarted = false;

  /// 视频兜底计时器：网络慢/解码卡住时，不能让用户无限停在开屏。
  Timer? _videoGuard;

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _seq = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _seqMs),
    );
    // Web 端不加载 3.2MB 生日视频：弱网/电信用户会卡在视频缓冲，直接走品牌段。
    _showBirthday = !kIsWeb && _inBirthdayWindow();
    if (_showBirthday) {
      _initVideo();
    } else {
      _startBrand();
    }
  }

  /// 生日限定窗口：12 月 8 日 – 12 月 12 日（本地时间），12 日结束后恢复纯品牌开屏
  bool _inBirthdayWindow() {
    final n = DateTime.now();
    return n.month == 12 && n.day >= 8 && n.day <= 12;
  }

  Future<void> _initVideo() async {
    // 7.2s 的生日视频在弱网下可能一直缓冲；最多等 8s，无论播到哪都进品牌段。
    _videoGuard = Timer(const Duration(seconds: 8), _goBrand);
    final c = VideoPlayerController.asset('assets/opening/birthday-opening.mp4');
    _video = c;
    try {
      // iOS 上偶发解码慢/黑屏，超过 3 秒就不再等，直接进品牌段
      await c.initialize().timeout(const Duration(seconds: 3));
      await c.setLooping(false);
      c.addListener(_onVideoTick);
      if (!mounted) return;
      setState(() => _videoReady = true);
      await c.play();
    } catch (_) {
      // 资源缺失/解码失败时不卡启动，直接进品牌段
      if (!mounted) return;
      _goBrand();
    }
  }

  void _onVideoTick() {
    final c = _video;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.position >= c.value.duration - const Duration(milliseconds: 150)) {
      _goBrand();
    }
  }

  void _toggleVideo() {
    final c = _video;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      c.pause();
      setState(() => _videoPaused = true);
    } else {
      c.play();
      setState(() => _videoPaused = false);
    }
  }

  void _goBrand() {
    if (_brandStarted) return;
    _brandStarted = true;
    _videoGuard?.cancel();
    _video?.pause();
    if (!mounted) return;
    setState(() {});
    _startBrand();
  }

  void _startBrand() {
    _seq.forward();
    Future.delayed(const Duration(milliseconds: _seqMs + 150), _enterApp);
  }

  Future<void> _enterApp() async {
    if (!mounted) return;
    final auth = ListenableProvider.of(context).auth;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, __, ___) =>
            auth.isLoggedIn ? const MainScaffold() : const AuthPage(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _videoGuard?.cancel();
    _video?.removeListener(_onVideoTick);
    _video?.dispose();
    _wave.dispose();
    _seq.dispose();
    super.dispose();
  }

  /// 把时间轴换算成某一段的 0~1 进度
  double _phase(double fromMs, double spanMs) {
    final ms = _seq.value * _seqMs;
    return ((ms - fromMs) / spanMs).clamp(0.0, 1.0);
  }

  double _ease(double v) => Curves.easeOutCubic.transform(v.clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (_showBirthday && !_brandStarted) return _birthdayStage();
    return _brandStage();
  }

  // ================= 第一段：生日开屏视频 =================
  Widget _birthdayStage() {
    return Scaffold(
      backgroundColor: const Color(0xFF080C18),
      body: Stack(
        children: [
          Center(
            child: _videoReady && _video != null
                ? GestureDetector(
                    onTap: _toggleVideo,
                    child: AspectRatio(
                      aspectRatio: _video!.value.aspectRatio,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          VideoPlayer(_video!),
                          if (_videoPaused)
                            Container(
                              width: 72,
                              height: 72,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.4),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.play_arrow_rounded,
                                  color: Colors.white, size: 40),
                            ),
                        ],
                      ),
                    ),
                  )
                : const SizedBox(
                    width: 42,
                    height: 42,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.4, color: Colors.white24),
                  ),
          ),
          // 顶部渐变 + 跳过
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 96,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.45),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 8,
            child: SafeArea(
              child: TextButton.icon(
                onPressed: _goBrand,
                icon: const Icon(Icons.skip_next_rounded,
                    color: Colors.white70, size: 18),
                label: const Text('跳过',
                    style: TextStyle(color: Colors.white70, fontSize: 13)),
                style: TextButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.10),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20)),
                ),
              ),
            ),
          ),
          // 底部进度条
          Positioned(
            left: 28,
            right: 28,
            bottom: 26,
            child: SafeArea(
              top: false,
              child: _videoProgress(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _videoProgress() {
    final c = _video;
    if (c == null || !c.value.isInitialized) {
      return const SizedBox(height: 2);
    }
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final dur = c.value.duration.inMilliseconds;
        final pos = c.value.position.inMilliseconds;
        final v = dur <= 0 ? 0.0 : (pos / dur).clamp(0.0, 1.0);
        return ClipRRect(
          borderRadius: BorderRadius.circular(2),
          child: LinearProgressIndicator(
            value: v,
            minHeight: 2.5,
            backgroundColor: Colors.white.withValues(alpha: 0.18),
            valueColor:
                const AlwaysStoppedAnimation<Color>(Color(0xFFBFD8FF)),
          ),
        );
      },
    );
  }

  // ================= 第二段：品牌 logo 开屏（优化版） =================
  Widget _brandStage() {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: AppColors.backgroundGradient,
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Stack(
          children: [
            // 呼吸光晕
            AnimatedBuilder(
              animation: _wave,
              builder: (context, _) {
                final breathe = 0.5 + 0.5 * math.sin(_wave.value * 2 * math.pi);
                return Stack(
                  children: [
                    Positioned(
                      top: -120,
                      right: -90,
                      child: _Glow(
                        size: 320 + 26 * breathe,
                        color: Colors.white.withValues(
                            alpha: 0.14 + 0.05 * breathe),
                      ),
                    ),
                    Positioned(
                      bottom: -140,
                      left: -110,
                      child: _Glow(
                        size: 360 + 30 * (1 - breathe),
                        color: const Color(0xFFFFD9DE).withValues(
                            alpha: 0.20 + 0.06 * (1 - breathe)),
                      ),
                    ),
                  ],
                );
              },
            ),
            SafeArea(
              child: Center(
                child: AnimatedBuilder(
                  animation: _seq,
                  builder: (context, _) {
                    final intro = _ease(_phase(0, 520));
                    final reveal = _phase(450, 1050);
                    final glint = _phase(1500, 800);
                    final waveA =
                        _phase(1150, 450) * (1 - _phase(2250, 450));
                    final quoteA = _phase(1650, 550);
                    return Opacity(
                      opacity: intro,
                      child: Transform.translate(
                        offset: Offset(0, 18 * (1 - intro)),
                        child: Transform.scale(
                          scale: 0.985 + 0.015 * intro,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              // 品牌字标：字距随入场微微展开
                              AnimatedBuilder(
                                animation: _seq,
                                builder: (context, _) {
                                  final ls = 1.2 + 1.8 * intro;
                                  return Text(
                                    'Hi, Swifties',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 36,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: ls,
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: AppSpacing.gapMedium),
                              _HandwrittenSignature(
                                reveal: _ease(reveal),
                                glint: glint,
                              ),
                              const SizedBox(height: 22),
                              Opacity(
                                opacity: waveA,
                                child: _SoundWave(controller: _wave),
                              ),
                              const SizedBox(height: AppSpacing.gapMedium),
                              Opacity(
                                opacity: quoteA,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 26),
                                  child: Text(
                                    'Long live the walls we crashed through.',
                                    textAlign: TextAlign.center,
                                    style: AppTextStyles.captionStyle(context)
                                        .copyWith(
                                      color: Colors.white.withValues(alpha: 0.74),
                                      fontSize: 13.5,
                                      height: 1.5,
                                      letterSpacing: 0.3,
                                      fontStyle: FontStyle.italic,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Opacity(
                                opacity: quoteA,
                                child: Text(
                                  '2006 – 2026',
                                  style: AppTextStyles.captionStyle(context)
                                      .copyWith(
                                    color: Colors.white54,
                                    fontSize: 11.5,
                                    letterSpacing: 1.6,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            // 底部细进度线
            Positioned(
              left: 48,
              right: 48,
              bottom: 34,
              child: SafeArea(
                top: false,
                child: AnimatedBuilder(
                  animation: _seq,
                  builder: (context, _) => ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: _seq.value,
                      minHeight: 2,
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(Colors.white70),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 手写签名：自上而下逐行浮现，浮现完成后有一道微光斜掠过笔画
class _HandwrittenSignature extends StatelessWidget {
  /// 0~1：笔迹浮现进度
  final double reveal;

  /// 0~1：高光带横掠进度
  final double glint;

  const _HandwrittenSignature({required this.reveal, required this.glint});

  static const double _w = 286;
  static const double _h = _w * 544 / 916;

  @override
  Widget build(BuildContext context) {
    Widget handwriting() => Image.asset(
          'assets/handwriting/long_live_handwriting.png',
          width: _w,
          height: _h,
          fit: BoxFit.contain,
          filterQuality: FilterQuality.high,
          errorBuilder: (_, __, ___) => const SizedBox(width: _w, height: _h),
        );

    // 顶部先露、底部留柔边；reveal=0 时整幅不可见
    const edge = 0.20;
    final end = (reveal * (1 + edge)).clamp(0.0, 1.0);
    final start = (end - edge).clamp(0.0, 1.0);

    return SizedBox(
      width: _w,
      height: _h,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 1. 逐行浮现：用竖直渐变把还没“写到”的部分裁掉
          ShaderMask(
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.white, Colors.white, Colors.transparent],
              stops: [0.0, start, end],
            ).createShader(rect),
            blendMode: BlendMode.dstIn,
            child: handwriting(),
          ),
          // 2. 微光扫过：只作用在笔画上（srcATop 沿用手写图的不透明度）
          if (glint > 0 && glint < 1)
            ShaderMask(
              shaderCallback: (rect) => LinearGradient(
                begin: Alignment(-1.6 + 3.2 * glint, -1),
                end: Alignment(-0.6 + 3.2 * glint, 1),
                colors: const [
                  Colors.transparent,
                  Color(0xFFFFF6F2),
                  Color(0xFFFFFFFF),
                  Color(0xFFFFF6F2),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.34, 0.5, 0.66, 1.0],
              ).createShader(rect),
              blendMode: BlendMode.srcATop,
              child: handwriting(),
            ),
          // 3. 笔迹里的小星点
          Positioned.fill(
            child: CustomPaint(
              painter: _SparklePainter(progress: reveal, glint: glint),
            ),
          ),
        ],
      ),
    );
  }
}

/// 星星点点的闪光：出现在笔画周围，各自错开淡入淡出
class _SparklePainter extends CustomPainter {
  final double progress;
  final double glint;

  _SparklePainter({required this.progress, required this.glint});

  /// 位置（相对画布 0~1）、大小、起始进度、持续进度
  static const List<List<double>> _spots = [
    [0.10, 0.20, 7.0, 0.30, 0.30],
    [0.88, 0.12, 5.0, 0.45, 0.26],
    [0.30, 0.88, 6.0, 0.60, 0.28],
    [0.74, 0.66, 4.5, 0.72, 0.24],
    [0.50, 0.02, 5.5, 0.86, 0.26],
    [0.20, 0.52, 4.0, 0.96, 0.22],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in _spots) {
      final start = s[3];
      final span = s[4];
      final t = (progress - start) / span;
      if (t <= 0 || t >= 1) continue;
      final k = math.sin(t * math.pi); // 0→1→0
      final r = s[2] * (0.55 + 0.45 * k);
      final c = Offset(s[0] * size.width, s[1] * size.height);
      _drawStar(canvas, c, r, k);
    }
  }

  void _drawStar(Canvas canvas, Offset c, double r, double strength) {
    // 柔光底
    final halo = Paint()
      ..shader = RadialGradient(
        colors: [
          Color.fromRGBO(255, 246, 242, 0.55 * strength),
          const Color.fromRGBO(255, 226, 232, 0.0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r * 2.6));
    canvas.drawCircle(c, r * 2.6, halo);

    final ray = Path()
      ..moveTo(0, -r)
      ..quadraticBezierTo(r * 0.12, -r * 0.12, 0, 0)
      ..quadraticBezierTo(-r * 0.12, -r * 0.12, 0, -r);
    final p = Paint()
      ..color = Color.fromRGBO(255, 250, 247, 0.95 * strength)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.10);
    for (var i = 0; i < 4; i++) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(i * math.pi / 2);
      canvas.drawPath(ray, p);
      canvas.restore();
    }
    canvas.drawCircle(c, r * 0.16, p);
  }

  @override
  bool shouldRepaint(_SparklePainter old) =>
      old.progress != progress || old.glint != glint;
}

class _Glow extends StatelessWidget {
  final double size;
  final Color color;

  const _Glow({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}

/// 跳动的声波：每根竖条按正弦相位错开起伏
class _SoundWave extends StatelessWidget {
  final AnimationController controller;

  const _SoundWave({required this.controller});

  static const List<double> _base = [
    10, 18, 26, 14, 22, 30, 16, 24, 12, 20, 28, 14,
  ];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: AnimatedBuilder(
        animation: controller,
        builder: (context, _) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: List.generate(_base.length, (i) {
              final phase = controller.value * 2 * math.pi + i * 0.55;
              final wave = (math.sin(phase) + 1) / 2; // 0~1
              final height = _base[i] * 0.45 + _base[i] * 0.85 * wave;
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Container(
                  width: 4,
                  height: height,
                  decoration: BoxDecoration(
                    color: Colors.white
                        .withValues(alpha: 0.75 + 0.25 * wave),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
