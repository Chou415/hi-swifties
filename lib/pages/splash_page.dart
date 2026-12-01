import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'auth_page.dart';

/// 启动页：品牌渐变 + 「Hi, Swifties」淡入 + 手写签名逐行浮现并掠过一点光
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  /// 声波循环
  late final AnimationController _wave;

  /// 主时间轴：0 标题 → 0.65 手写浮现 → 1.9 光泽扫过 → 3.6 进 App
  late final AnimationController _seq;

  static const int _seqMs = 3800;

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
    )..forward();
    _goNext();
  }

  Future<void> _goNext() async {
    await Future.delayed(const Duration(milliseconds: _seqMs));
    if (!mounted) return;
    final auth = ListenableProvider.of(context).auth;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            auth.isLoggedIn ? const MainScaffold() : const AuthPage(),
      ),
    );
  }

  @override
  void dispose() {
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
            Positioned(
              top: -120,
              right: -90,
              child: _Glow(size: 320, color: Colors.white.withOpacity(0.14)),
            ),
            Positioned(
              bottom: -140,
              left: -110,
              child: _Glow(
                size: 360,
                color: const Color(0xFFFFD9DE).withOpacity(0.22),
              ),
            ),
            SafeArea(
              child: Center(
                child: AnimatedBuilder(
                  animation: _seq,
                  builder: (context, _) {
                    final intro = _ease(_phase(0, 650));
                    final reveal = _phase(650, 1350);
                    final glint = _phase(1900, 1050);
                    return Opacity(
                      opacity: intro,
                      child: Transform.translate(
                        offset: Offset(0, 18 * (1 - intro)),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text(
                              'Hi, Swifties',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 36,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.2,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.gapMedium),
                            _HandwrittenSignature(
                              reveal: _ease(reveal),
                              glint: glint,
                            ),
                            const SizedBox(height: 22),
                            _SoundWave(controller: _wave),
                            const SizedBox(height: AppSpacing.gapMedium),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 26),
                              child: Text(
                                'Long live the walls we crashed through.',
                                textAlign: TextAlign.center,
                                style: AppTextStyles.captionStyle(context).copyWith(
                                  color: Colors.white.withValues(alpha: 0.74),
                                  fontSize: 13.5,
                                  height: 1.5,
                                  letterSpacing: 0.3,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '2006 – 2026',
                              style: AppTextStyles.captionStyle(context).copyWith(
                                color: Colors.white54,
                                fontSize: 11.5,
                                letterSpacing: 1.6,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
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
          Color.fromRGBO(255, 226, 232, 0.0),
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
          gradient: RadialGradient(colors: [color, color.withOpacity(0)]),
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
                    color: Colors.white.withOpacity(0.75 + 0.25 * wave),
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
