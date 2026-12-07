import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 圆形浅底按钮：顶部标题栏右侧那一排
class CircleGhostButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final Widget? child;
  final double size;

  const CircleGhostButton({
    super.key,
    this.icon = Icons.more_horiz,
    this.onTap,
    this.child,
    this.size = 38,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0x1AC76B72),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Center(
          child: child ??
              Icon(icon, size: size * 0.46, color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

/// 白底圆角卡片
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? color;

  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.paddingCard),
    this.radius = AppSpacing.radiusCard,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.card(context),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: const Color(0x14D98A90),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// 分段胶囊：For you / Following / Clips
class SegmentedPill extends StatelessWidget {
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  const SegmentedPill({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFF7E6E6),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: List.generate(labels.length, (i) {
          final active = i == index;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(i),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOutCubic,
                height: 38,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: active
                      ? const LinearGradient(
                          colors: [
                            Color(0xFFF2635F),
                            Color(0xFFFF8A6A),
                            Color(0xFFF07BA8),
                          ],
                        )
                      : null,
                ),
                child: Center(
                  child: Text(
                    labels[i],
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? Colors.white : Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

/// 渐变胶囊按钮：Follow / 发布
class GradientPillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  const GradientPillButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: const LinearGradient(
            colors: [Color(0xFFF2635F), Color(0xFFFF8A6A), Color(0xFFF58FB0)],
          ),
          boxShadow: [
            BoxShadow(
              color: const Color(0x33F2635F),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: Colors.white),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 顶部 Story 圆形头像：渐变外环 + 底部标签
class StoryBubble extends StatelessWidget {
  final String label;
  final String imagePath;
  final bool live;
  final bool showPlus;
  final VoidCallback? onTap;

  const StoryBubble({
    super.key,
    required this.label,
    required this.imagePath,
    this.live = false,
    this.showPlus = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 68,
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 58,
                  height: 58,
                  padding: const EdgeInsets.all(2.2),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFFF2635F),
                        Color(0xFFFFB07A),
                        Color(0xFFCE7BD8),
                      ],
                    ),
                  ),
                  child: ClipOval(
                    child: _avatar(),
                  ),
                ),
                if (showPlus)
                  Positioned(
                    bottom: -2,
                    right: 0,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF2635F),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.add, size: 12, color: Colors.white),
                    ),
                  ),
                if (live)
                  Positioned(
                    top: -6,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF2635F),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                        child: const Text(
                          '直播',
                          style: TextStyle(
                            fontSize: 7.5,
                            height: 1.2,
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _avatar() {
    if (imagePath.startsWith('http') || imagePath.startsWith('/')) {
      return Image.network(
        imagePath,
        fit: BoxFit.cover,
        width: 54,
        height: 54,
        errorBuilder: (_, __, ___) => _fallback(),
      );
    }
    return Image.asset(
      imagePath,
      fit: BoxFit.cover,
      width: 54,
      height: 54,
      errorBuilder: (_, __, ___) => _fallback(),
    );
  }

  Widget _fallback() => Container(
        color: AppColors.primaryLight,
        child: const Icon(Icons.person, size: 24, color: AppColors.primary),
      );
}

/// 顶部手写体标题（Caveat 字体）
class HandwrittenTitle extends StatelessWidget {
  final String text;
  final double size;

  const HandwrittenTitle(this.text, {super.key, this.size = 30});

  @override
  Widget build(BuildContext context) {
    // 用文字前景渐变代替 ShaderMask：ShaderMask 的图层按文本布局裁剪，
    // 手写字形比行高高，顶部会被切掉。
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 320.0;
        final shader = const LinearGradient(
          colors: [Color(0xFFE85A6B), Color(0xFFD066B8)],
        ).createShader(Rect.fromLTWH(0, 0, w, size * 1.9));
        return Text(
          text,
          style: TextStyle(
            fontFamily: 'Handwritten',
            fontSize: size,
            height: 1.35,
            fontWeight: FontWeight.w600,
            foreground: Paint()..shader = shader,
          ),
        );
      },
    );
  }
}

/// 刷新按钮：点击后图标转圈，等 onRefresh 完成才停，四个 tab 共用
class RefreshGhostButton extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final double size;

  const RefreshGhostButton({
    super.key,
    required this.onRefresh,
    this.size = 38,
  });

  @override
  State<RefreshGhostButton> createState() => _RefreshGhostButtonState();
}

class _RefreshGhostButtonState extends State<RefreshGhostButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 850),
  );
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    _c.repeat();
    try {
      await widget.onRefresh();
    } catch (_) {}
    if (!mounted) return;
    _c.stop();
    _c.value = 0;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _run,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: const Color(0x1AC76B72),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Center(
          child: RotationTransition(
            turns: _c,
            child: Icon(
              Icons.refresh_rounded,
              size: widget.size * 0.48,
              color: _busy ? AppColors.primary : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// AppBar 里的刷新按钮：忙碌时换成小转圈，社区/关注页用
class RefreshIconAction extends StatefulWidget {
  final Future<void> Function() onRefresh;
  final String tooltip;

  const RefreshIconAction({
    super.key,
    required this.onRefresh,
    this.tooltip = '刷新',
  });

  @override
  State<RefreshIconAction> createState() => _RefreshIconActionState();
}

class _RefreshIconActionState extends State<RefreshIconAction> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: widget.tooltip,
      onPressed: _busy ? null : _run,
      icon: _busy
          ? const SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.primary,
              ),
            )
          : const Icon(Icons.refresh_rounded),
    );
  }
}
