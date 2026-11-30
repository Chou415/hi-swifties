import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'auth_page.dart';

/// 启动页：品牌渐变 + 「Hi, Swifties」淡入 + 手写体签名打字机 + 声波
class SplashPage extends StatefulWidget {
  const SplashPage({super.key});

  @override
  State<SplashPage> createState() => _SplashPageState();
}

class _SplashPageState extends State<SplashPage> with TickerProviderStateMixin {
  late final AnimationController _waveController;
  late final AnimationController _introController;
  late final Animation<double> _titleFade;
  late final Animation<double> _titleRise;

  Timer? _typer;
  int _typed = 0;

  /// 手写签名，按行拆分做逐字打字（打完上一行接着打下一行）
  static const List<String> _lines = [
    'Long live all the magic',
    'we made',
  ];
  static const String _heart = '♡';

  int get _allChars =>
      _lines.fold<int>(0, (sum, l) => sum + l.length) + _heart.length;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _introController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _titleFade = CurvedAnimation(parent: _introController, curve: Curves.easeOut);
    _titleRise = Tween<double>(begin: 18, end: 0).animate(
      CurvedAnimation(parent: _introController, curve: Curves.easeOutCubic),
    );
    _introController.forward();

    // 标题站稳之后开始逐字打出签名
    Future.delayed(const Duration(milliseconds: 520), () {
      if (!mounted) return;
      _startTyping();
    });
    _goHome();
  }

  void _startTyping() {
    _typer?.cancel();
    _typer = Timer.periodic(const Duration(milliseconds: 58), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _typed++);
      if (_typed >= _allChars) timer.cancel();
    });
  }

  Future<void> _goHome() async {
    // 等签名打完，再留一点呼吸时间，不让用户干等太久
    await Future.delayed(const Duration(milliseconds: 3400));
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
    _typer?.cancel();
    _waveController.dispose();
    _introController.dispose();
    super.dispose();
  }

  /// 第 [index] 行已打出的部分
  String _lineAt(int index) {
    var remaining = _typed;
    for (var i = 0; i < _lines.length; i++) {
      final line = _lines[i];
      if (remaining <= 0) return '';
      if (remaining >= line.length) {
        if (i == index) return line;
        remaining -= line.length;
        continue;
      }
      if (i == index) return line.substring(0, remaining);
      remaining -= line.length;
    }
    return '';
  }

  /// 光标应落在当前正在打的那一行
  bool _isCaretLine(int index) {
    var consumed = _lines.fold<int>(0, (sum, l) => sum + l.length);
    if (_typed >= consumed) return false;
    var acc = 0;
    for (var i = 0; i < _lines.length; i++) {
      acc += _lines[i].length;
      if (_typed <= acc) return i == index;
    }
    return false;
  }

  bool get _heartVisible => _typed >= _allChars;

  @override
  Widget build(BuildContext context) {
    const handStyle = TextStyle(
      fontFamily: 'Handwritten',
      fontSize: 30,
      height: 1.35,
      color: Color(0xFFFFF1EC),
      letterSpacing: 0.6,
    );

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
            // 柔光，避免大面积纯色显得空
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
                  animation: _introController,
                  builder: (context, child) {
                    return Opacity(
                      opacity: _titleFade.value,
                      child: Transform.translate(
                        offset: Offset(0, _titleRise.value),
                        child: child,
                      ),
                    );
                  },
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
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 34),
                        child: Column(
                          children: [
                            for (var i = 0; i < _lines.length; i++)
                              _HandwrittenLine(
                                text: _lineAt(i),
                                style: handStyle,
                                showCaret: _typed > 0 && _isCaretLine(i),
                                caretBlink: _waveController,
                              ),
                            AnimatedOpacity(
                              opacity: _heartVisible ? 1 : 0,
                              duration: const Duration(milliseconds: 400),
                              child: Text(
                                _heart,
                                style: handStyle.copyWith(
                                  fontSize: 24,
                                  color: const Color(0xFFFFD9DE),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.gapLarge),
                      _SoundWave(controller: _waveController),
                      const SizedBox(height: AppSpacing.gapMedium),
                      Text(
                        '2006 – 2026 · More Than Music',
                        style: AppTextStyles.captionStyle(context)
                            .copyWith(color: Colors.white70),
                      ),
                    ],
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

/// 单行手写文字 + 行尾光标，光标紧贴最后一个字符
class _HandwrittenLine extends StatelessWidget {
  final String text;
  final TextStyle style;
  final bool showCaret;
  final AnimationController caretBlink;

  const _HandwrittenLine({
    required this.text,
    required this.style,
    required this.showCaret,
    required this.caretBlink,
  });

  @override
  Widget build(BuildContext context) {
    // 固定行高，避免空行时布局跳动
    return SizedBox(
      height: 41,
      child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(text, style: style, textAlign: TextAlign.center),
        if (showCaret)
          AnimatedBuilder(
            animation: caretBlink,
            builder: (context, _) {
              final v = (math.sin(caretBlink.value * 2 * math.pi) + 1) / 2;
              return Opacity(
                opacity: 0.25 + 0.75 * v,
                child: Container(
                  width: 2.4,
                  height: 26,
                  margin: const EdgeInsets.only(left: 2, bottom: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFD9DE),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              );
            },
          ),
      ],
      ),
      ),
    );
  }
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
          gradient: RadialGradient(
            colors: [color, color.withOpacity(0)],
          ),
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
      height: 60,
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
