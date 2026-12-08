import 'dart:convert';
import 'dart:ui' show ImageByteFormat;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;

import '../data/auth_api.dart';
import '../data/image_upload.dart';
import '../main.dart';
import '../models/comment.dart';
import '../models/post.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/adaptive_photo.dart';
import '../widgets/app_image.dart';
import 'image_viewer_page.dart';
import 'user_profile_page.dart';

/// 帖子详情页：正文、楼中楼回复、评论点赞、点赞收藏、分享卡片。
class PostDetailPage extends StatefulWidget {
  final Post post;
  const PostDetailPage({super.key, required this.post});

  @override
  State<PostDetailPage> createState() => _PostDetailPageState();
}

class _PostDetailPageState extends State<PostDetailPage> {
  static const _emojis = [
    '😀', '😄', '😁', '😆', '😊', '😍', '🥰', '😘',
    '😂', '🤣', '🥹', '😭', '😤', '🤯', '😴', '🥳',
    '🤩', '😎', '🙃', '😉', '🤗', '🙌', '👏', '✌️',
    '👍', '🫶', '💃', '🎤', '🎸', '🎹', '🎧', '💿',
    '🎵', '💚', '🎻', '✨', '🔥', '❤️', '💛', '💙',
    '🤍', '🖤', '💜', '🌟', '🌈', '🕯️', '📀', '🥂',
  ];

  final _commentController = TextEditingController();
  final FocusNode _commentFocus = FocusNode();
  final List<String> _images = [];
  final _cardKey = GlobalKey();
  bool _showEmoji = false;
  bool _commentsRequested = false;
  bool _sending = false;
  String? _sendHint;
  Comment? _replyTo;

  @override
  void initState() {
    super.initState();
    // 键盘弹出来就把表情面板收掉，两者抢位置会把输入框顶出屏幕
    _commentFocus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_commentFocus.hasFocus && _showEmoji && mounted) {
      setState(() => _showEmoji = false);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_commentsRequested) return;
    _commentsRequested = true;
    // 在线模式下按需拉取本帖评论；离线模式内部直接返回
    ListenableProvider.of(context).comments.loadForPost(widget.post.id).whenComplete(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  void _insertEmoji(String emoji) {
    final text = _commentController.text;
    final sel = _commentController.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    final newText = text.replaceRange(start, end, emoji);
    _commentController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
    if (mounted) setState(() {});
  }

  void _toggleEmoji() {
    final opening = !_showEmoji;
    setState(() => _showEmoji = opening);
    if (opening) {
      _commentFocus.unfocus(); // 先收键盘，表情面板才有地方显示
    } else {
      _commentFocus.requestFocus();
    }
  }

  void _closeEmoji() {
    if (_showEmoji && mounted) setState(() => _showEmoji = false);
  }

  Future<void> _pickImage() async {
    if (_images.length >= 3) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('一条评论最多 3 张图')));
      return;
    }
    final path = await NativeBridge.pickImage();
    if (path == null || !mounted) return;
    setState(() => _images.add(path));
  }

  Future<void> _sendComment() async {
    if (_sending) return;
    final text = _commentController.text.trim();
    if (text.isEmpty && _images.isEmpty) return;
    final provider = ListenableProvider.of(context);
    final author = provider.auth.remoteUser?.nickname ??
        provider.auth.currentAccount?.nickname ??
        'Swiftie_13';

    setState(() {
      _sending = true;
      _sendHint = _images.isEmpty ? null : '准备上传…';
    });

    // 评论配图先上传，换成跨设备可访问的地址（未接后端时原样返回）
    final images = await ImageUploadService.uploadAll(
      List<String>.from(_images),
      onProgress: (done, total) {
        if (!mounted) return;
        setState(() => _sendHint = done >= total ? '发送中…' : '上传图片 $done/$total');
      },
    );
    if (!mounted) return;
    if (ImageUploadService.hasLocal(images) && ImageUploadService.canUpload) {
      setState(() {
        _sending = false;
        _sendHint = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('图片没传上去：${ImageUploadService.lastError ?? '网络异常'}'),
      ));
      return;
    }
    if (_images.isNotEmpty) setState(() => _sendHint = '发送中…');

    try {
      await provider.comments.addComment(
        postId: widget.post.id,
        authorName: author,
        content: text,
        images: images,
        parentId: _replyTo?.id,
        replyTo: _replyTo?.authorName,
      );
      await provider.user.addPoints(5, '发表评论');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _sendHint = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('发送失败：${e.message}')),
      );
      return;
    }
    if (!mounted) return;
    _commentController.clear();
    setState(() {
      _images.clear();
      _showEmoji = false;
      _replyTo = null;
      _sending = false;
      _sendHint = null;
    });
  }

  void _openAuthor() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserProfilePage(
          authorId: widget.post.authorId,
          authorName: widget.post.authorName,
          avatar: widget.post.authorAvatar,
        ),
      ),
    );
  }

  Future<void> _toggleCommentLike(Comment c) async {
    final store = ListenableProvider.of(context).comments;
    final pending = store.toggleLike(c.id);
    if (mounted) setState(() {}); // 乐观值先上屏
    await pending;
    if (mounted) setState(() {});
  }

  Future<void> _openShareCard() async {
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('分享卡片'),
        content: SingleChildScrollView(child: _shareCardWidget()),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            onPressed: _saveCard,
            icon: const Icon(Icons.save_alt),
            label: const Text('保存到本地'),
          ),
        ],
      ),
    );
  }

  Widget _shareCardWidget() {
    return RepaintBoundary(
      key: _cardKey,
      child: Container(
        width: 300,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.primary, Color(0xFFF4A6C6)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Icon(Icons.music_note, color: Colors.white, size: 22),
                const SizedBox(width: 8),
                const Text(
                  'Hi, Swifties',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  widget.post.timeText,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              widget.post.authorName,
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Text(
              widget.post.content,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.5,
              ),
            ),
            if (widget.post.tag != null) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '#${widget.post.tag}',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 18),
            const Text(
              'Taylor Swift 粉丝站 · 保存后分享给其他 Swiftie',
              style: TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _saveCard() async {
    final boundary =
        _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    if (bytes == null) return;
    final b64 = base64Encode(bytes.buffer.asUint8List());
    final path = await NativeBridge.saveToGallery(base64: b64);
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(path == null ? '保存失败' : '分享卡片已保存到系统相册')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final roots = provider.comments.rootComments(widget.post.id);
    final commentCount = provider.comments.countForPost(widget.post.id);
    final store = provider.posts;
    final liked = store.isLiked(widget.post.id);
    final bookmarked = store.isBookmarked(widget.post.id);

    return Scaffold(
      appBar: AppBar(
        title: const Text('帖子'),
        actions: [
          IconButton(
            tooltip: '生成分享卡片',
            onPressed: _openShareCard,
            icon: const Icon(Icons.ios_share),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.paddingPage),
              children: [
          Row(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _openAuthor,
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor:
                      Theme.of(context).colorScheme.primaryContainer,
                  child: Icon(Icons.person,
                      size: 18,
                      color: Theme.of(context).colorScheme.primary),
                ),
              ),
              const SizedBox(width: AppSpacing.gapSmall),
              Expanded(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _openAuthor,
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.post.authorName,
                        style: AppTextStyles.titleCardStyle(context)),
                    Text(widget.post.timeText,
                        style: AppTextStyles.captionStyle(context)),
                  ],
                ),
                ),
              ),
              if (widget.post.tag != null)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                  ),
                  child: Text(
                    widget.post.tag!,
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Text(widget.post.content, style: AppTextStyles.bodyStyle(context)),
          const SizedBox(height: AppSpacing.gapMedium),
          if (widget.post.images.isNotEmpty)
            Column(
              children: widget.post.images
                  .asMap()
                  .entries
                  .map(
                    (entry) => Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpacing.gapSmall),
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ImageViewerPage(
                              paths: widget.post.images,
                              initialIndex: entry.key,
                            ),
                          ),
                        ),
                        child: AdaptivePhoto(
                          path: entry.value,
                          radius: AppSpacing.radiusImage,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: AppSpacing.gapMedium),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _DetailAction(
                icon: liked ? Icons.favorite : Icons.favorite_border,
                count: store.likesOf(widget.post),
                color: liked ? const Color(0xFFE0245E) : null,
                onTap: () async {
                  final pending = store.toggleLike(widget.post.id);
                  if (mounted) setState(() {});
                  await pending;
                  if (!mounted) return;
                  setState(() {});
                  final err = store.takeActionError();
                  if (err != null) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(err)));
                  }
                },
              ),
              _DetailAction(
                icon: Icons.chat_bubble_outline,
                count: commentCount,
              ),
              _DetailAction(
                icon: bookmarked ? Icons.bookmark : Icons.bookmark_border,
                count: store.bookmarksOf(widget.post),
                color: bookmarked ? AppColors.primary : null,
                onTap: () async {
                  final pending = store.toggleBookmark(widget.post.id);
                  if (mounted) setState(() {});
                  final added = await pending;
                  if (!mounted) return;
                  setState(() {});
                  final err = store.takeActionError();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(err ?? (added ? '已收藏这条帖子' : '已取消收藏'))),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Divider(color: Theme.of(context).colorScheme.outlineVariant),
          const SizedBox(height: AppSpacing.gapSmall),
          Text('评论（$commentCount）',
              style: AppTextStyles.titleCardStyle(context)),
          const SizedBox(height: AppSpacing.gapSmall),
          if (roots.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.paddingCard),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                boxShadow: AppSpacing.cardShadow,
              ),
              child: const Text('还没有评论，来抢沙发～'),
            )
          else
            ...roots.map((c) => _CommentTile(
                  comment: c,
                  replies: provider.comments.repliesOf(c.id),
                  onLike: _toggleCommentLike,
                  onReply: (target) => setState(() => _replyTo = target),
                )),
              ],
            ),
          ),
          _buildComposer(context),
        ],
      ),
    );
  }

  /// 评论输入条：输入框和发送键始终固定在最下面，表情面板 / 图片预览都在它上面，
  /// 不再用 BottomAppBar（它高度固定，内容一多发送键就被裁掉，键盘一顶更按不到）。
  Widget _buildComposer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final panelMax = (MediaQuery.of(context).size.height * 0.38).clamp(150.0, 240.0);

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_replyTo != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '回复 ${_replyTo!.authorName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.captionStyle(context),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => setState(() => _replyTo = null),
                      child: const Padding(
                        padding: EdgeInsets.all(2),
                        child: Icon(Icons.close, size: 16),
                      ),
                    ),
                  ],
                ),
              ),
            if (_images.isNotEmpty)
              Container(
                height: 62,
                margin: const EdgeInsets.only(top: 6),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  itemCount: _images.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => Stack(
                    children: [
                      AppImage(path: _images[i], width: 56, height: 56, radius: 8),
                      Positioned(
                        right: 0,
                        top: 0,
                        child: GestureDetector(
                          onTap: () => setState(() => _images.removeAt(i)),
                          child: Container(
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            padding: const EdgeInsets.all(2),
                            child: const Icon(Icons.close, size: 12, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_showEmoji)
              Container(
                constraints: BoxConstraints(maxHeight: panelMax),
                margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Text('表情', style: AppTextStyles.captionStyle(context)),
                        const Spacer(),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          onPressed: _closeEmoji,
                          icon: const Icon(Icons.keyboard_outlined, size: 18),
                          tooltip: '收起表情，回到键盘',
                        ),
                      ],
                    ),
                    Flexible(
                      child: GridView.builder(
                        padding: EdgeInsets.zero,
                        gridDelegate:
                            const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 44,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                        itemCount: _emojis.length,
                        itemBuilder: (context, i) => InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _insertEmoji(_emojis[i]),
                          child: Center(
                            child: Text(_emojis[i], style: const TextStyle(fontSize: 22)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 6, 6, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _toggleEmoji,
                    icon: Icon(
                      _showEmoji ? Icons.keyboard_alt_outlined : Icons.emoji_emotions_outlined,
                      color: scheme.outline,
                    ),
                    tooltip: '表情',
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _pickImage,
                    icon: Icon(Icons.image_outlined, color: scheme.outline),
                    tooltip: '发图片',
                  ),
                  Expanded(
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 40),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                      ),
                      child: TextField(
                        controller: _commentController,
                        focusNode: _commentFocus,
                        onTap: _closeEmoji,
                        minLines: 1,
                        maxLines: 4,
                        style: const TextStyle(fontSize: 14),
                        decoration: InputDecoration(
                          hintText: _replyTo == null
                              ? '写下你的评论…'
                              : '回复 ${_replyTo!.authorName}…',
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(vertical: 9),
                        ),
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendComment(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  if (_sendHint != null)
                    Padding(
                      padding: const EdgeInsets.only(right: 2, bottom: 8),
                      child: Text(
                        _sendHint!,
                        style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                      ),
                    ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _sending ? null : _sendComment,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.send, color: scheme.primary),
                    tooltip: '发送',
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

class _CommentTile extends StatelessWidget {
  final Comment comment;
  final List<Comment> replies;
  final Future<void> Function(Comment) onLike;
  final void Function(Comment) onReply;

  const _CommentTile({
    required this.comment,
    required this.replies,
    required this.onLike,
    required this.onReply,
  });

  @override
  Widget build(BuildContext context) {
    final comments = ListenableProvider.of(context).comments;
    final liked = comments.isLiked(comment.id);

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.gapSmall),
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        boxShadow: AppSpacing.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor:
                    Theme.of(context).colorScheme.primaryContainer,
                child: Icon(Icons.person,
                    size: 14,
                    color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(width: AppSpacing.gapSmall),
              Text(comment.authorName,
                  style: AppTextStyles.titleCardStyle(context)),
              const Spacer(),
              Text(comment.timeText, style: AppTextStyles.captionStyle(context)),
            ],
          ),
          if (comment.content.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(comment.content, style: AppTextStyles.bodyStyle(context)),
          ],
          if (comment.images.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: comment.images
                  .asMap()
                  .entries
                  .map((entry) => GestureDetector(
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ImageViewerPage(
                              paths: comment.images,
                              initialIndex: entry.key,
                            ),
                          ),
                        ),
                        child: AppImage(
                            path: entry.value, width: 92, height: 92, radius: 8),
                      ))
                  .toList(),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            children: [
              GestureDetector(
                onTap: () => onLike(comment),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                  child: Row(
                    children: [
                      Icon(
                        liked ? Icons.favorite : Icons.favorite_border,
                        size: 16,
                        color: liked
                            ? const Color(0xFFE0245E)
                            : Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(width: 4),
                      Text('${comments.likesOf(comment)}',
                          style: AppTextStyles.captionStyle(context)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () => onReply(comment),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                  child: Row(
                    children: [
                      Icon(Icons.reply,
                          size: 16,
                          color: Theme.of(context).colorScheme.outline),
                      const SizedBox(width: 4),
                      Text('回复', style: AppTextStyles.captionStyle(context)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (replies.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(left: 20, top: 8),
              padding: const EdgeInsets.only(left: 12),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              ),
              child: Column(
                children: replies
                    .map((r) => _ReplyTile(
                          comment: r,
                          onLike: onLike,
                          onReply: onReply,
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _ReplyTile extends StatelessWidget {
  final Comment comment;
  final Future<void> Function(Comment) onLike;
  final void Function(Comment) onReply;

  const _ReplyTile({
    required this.comment,
    required this.onLike,
    required this.onReply,
  });

  @override
  Widget build(BuildContext context) {
    final comments = ListenableProvider.of(context).comments;
    final liked = comments.isLiked(comment.id);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(
            text: TextSpan(
              style: AppTextStyles.bodyStyle(context),
              children: [
                TextSpan(
                  text: comment.authorName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (comment.replyTo != null)
                  TextSpan(
                    text: ' 回复 ${comment.replyTo}',
                    style: AppTextStyles.captionStyle(context),
                  ),
              ],
            ),
          ),
          if (comment.content.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(comment.content, style: AppTextStyles.bodyStyle(context)),
          ],
          Row(
            children: [
              GestureDetector(
                onTap: () => onLike(comment),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  child: Row(
                    children: [
                      Icon(
                        liked ? Icons.favorite : Icons.favorite_border,
                        size: 14,
                        color: liked
                            ? const Color(0xFFE0245E)
                            : Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(width: 4),
                      Text('${comments.likesOf(comment)}',
                          style: AppTextStyles.captionStyle(context)),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () => onReply(comment),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
                  child: Text('回复', style: AppTextStyles.captionStyle(context)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailAction extends StatelessWidget {
  final IconData icon;
  final int count;
  final Color? color;
  final VoidCallback? onTap;

  const _DetailAction({
    required this.icon,
    required this.count,
    this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
        child: Row(
          children: [
            Icon(
              icon,
              size: 22,
              color: color ?? Theme.of(context).colorScheme.outline,
            ),
            const SizedBox(width: 6),
            Text('$count', style: AppTextStyles.bodyStyle(context)),
          ],
        ),
      ),
    );
  }
}
