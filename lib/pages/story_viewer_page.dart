import 'package:flutter/material.dart';

import '../models/story.dart';
import '../widgets/app_image.dart';

/// 全屏故事查看器：进度条自动走、点两侧翻页、下滑关闭。
class StoryViewerPage extends StatefulWidget {
  final List<Story> stories;
  final int initialIndex;

  const StoryViewerPage({
    super.key,
    required this.stories,
    this.initialIndex = 0,
  });

  @override
  State<StoryViewerPage> createState() => _StoryViewerPageState();
}

class _StoryViewerPageState extends State<StoryViewerPage>
    with SingleTickerProviderStateMixin {
  static const Duration _perStory = Duration(seconds: 5);

  late final PageController _page;
  late final AnimationController _progress;
  late int _index;

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.stories.length - 1);
    _page = PageController(initialPage: _index);
    _progress = AnimationController(vsync: this, duration: _perStory)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      })
      ..forward();
  }

  @override
  void dispose() {
    _progress.dispose();
    _page.dispose();
    super.dispose();
  }

  void _next() {
    if (_index >= widget.stories.length - 1) {
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    _page.nextPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  void _prev() {
    if (_index <= 0) {
      _progress.forward(from: 0);
      return;
    }
    _page.previousPage(duration: const Duration(milliseconds: 220), curve: Curves.easeOut);
  }

  void _restartTimer() {
    _progress
      ..stop()
      ..forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 250) Navigator.of(context).maybePop();
        },
        child: Stack(
          children: [
            PageView.builder(
              controller: _page,
              itemCount: widget.stories.length,
              onPageChanged: (i) {
                setState(() => _index = i);
                _restartTimer();
              },
              itemBuilder: (ctx, i) => _storyPage(ctx, widget.stories[i]),
            ),

            // 点左侧上一张 / 右侧下一张
            Positioned.fill(
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _prev,
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: _next,
                    ),
                  ),
                ],
              ),
            ),

            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  children: [
                    const SizedBox(height: 6),
                    _progressBars(),
                    const SizedBox(height: 10),
                    _header(widget.stories[_index]),
                  ],
                ),
              ),
            ),

            Positioned(
              right: 10,
              top: 8,
              child: SafeArea(
                child: IconButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _progressBars() {
    return AnimatedBuilder(
      animation: _progress,
      builder: (_, __) => Row(
        children: List.generate(widget.stories.length, (i) {
          final value = i < _index
              ? 1.0
              : i == _index
                  ? _progress.value
                  : 0.0;
          return Expanded(
            child: Container(
              height: 2.6,
              margin: const EdgeInsets.symmetric(horizontal: 2),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: value,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _header(Story story) {
    return Row(
      children: [
        CircleAvatar(
          radius: 16,
          backgroundColor: Colors.white24,
          backgroundImage:
              story.avatar.startsWith('http') ? NetworkImage(story.avatar) : null,
          child: story.avatar.startsWith('http')
              ? null
              : const Icon(Icons.person, size: 18, color: Colors.white70),
        ),
        const SizedBox(width: 8),
        Text(
          story.userName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          story.timeText,
          style: const TextStyle(color: Colors.white70, fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _storyPage(BuildContext context, Story story) {
    return Stack(
      fit: StackFit.expand,
      children: [
        AppImage(path: story.mediaUrl, fit: BoxFit.contain),
        // 上下压暗，保证文字可读
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x66000000), Color(0x00000000), Color(0x00000000), Color(0x88000000)],
              stops: [0, 0.2, 0.7, 1],
            ),
          ),
        ),
        if (story.text.trim().isNotEmpty)
          Positioned(
            left: 20,
            right: 20,
            bottom: 56,
            child: Text(
              story.text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                height: 1.6,
                fontWeight: FontWeight.w500,
                shadows: [Shadow(blurRadius: 6, color: Colors.black87)],
              ),
            ),
          ),
      ],
    );
  }
}
