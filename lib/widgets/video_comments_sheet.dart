import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/comment_store.dart';
import '../main.dart';
import '../models/comment.dart';
import '../models/video_item.dart';
import '../theme/app_colors.dart';

/// 视频评论区（视频流和全屏播放页共用）。
///
/// 打开时先按 `video:<id>` 从服务端拉一次，保证换设备 / 重进页面也能看到别人的评论。
class VideoCommentsSheet extends StatefulWidget {
  final VideoItem video;

  const VideoCommentsSheet({super.key, required this.video});

  @override
  State<VideoCommentsSheet> createState() => _VideoCommentsSheetState();
}

class _VideoCommentsSheetState extends State<VideoCommentsSheet> {
  final _controller = TextEditingController();
  bool _sending = false;
  bool _loading = true;

  String get _key => 'video:${widget.video.id}';

  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  Future<void> _load() async {
    final provider = ListenableProvider.of(context);
    await provider.comments.loadForPost(_key);
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    final provider = ListenableProvider.of(context);
    if (!provider.auth.isLoggedIn && provider.comments.isRemote) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先登录再评论')),
      );
      return;
    }
    setState(() => _sending = true);
    try {
      await provider.comments.addComment(
        postId: _key,
        authorName: provider.user.nickname.isEmpty
            ? 'Swifties'
            : provider.user.nickname,
        content: text,
      );
      _controller.clear();
      if (mounted) FocusScope.of(context).unfocus();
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
    final list = store.rootComments(_key);

    // 键盘弹起时把面板整体抬高，否则输入框会被键盘盖住（iOS 尤其明显，
    // 表现就是"点了评论没法打字""面板被弹走"）
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final screenH = MediaQuery.sizeOf(context).height;
    final sheetH = (screenH * 0.62)
        .clamp(220.0, math.max(220.0, screenH - inset - 24))
        .toDouble();

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: inset),
      child: Container(
        height: sheetH,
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
            child: _loading && list.isEmpty
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation(Colors.white54),
                      ),
                    ),
                  )
                : list.isEmpty
                    ? const Center(
                        child: Text('还没有评论，来说两句',
                            style:
                                TextStyle(color: Colors.white38, fontSize: 13)),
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
                                            color: Colors.white70,
                                            fontSize: 12)),
                                    const SizedBox(height: 3),
                                    Text(c.content,
                                        style: const TextStyle(
                                            color: Colors.white, fontSize: 14)),
                                    const SizedBox(height: 3),
                                    Text(c.timeText,
                                        style: const TextStyle(
                                            color: Colors.white38,
                                            fontSize: 11)),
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
      ),
    );
  }
}
