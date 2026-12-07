import 'package:flutter/material.dart';

import '../main.dart';
import '../data/api_client.dart';
import '../models/post.dart';
import '../theme/app_colors.dart';
import '../widgets/app_image.dart';
import 'post_detail_page.dart';

/// 他人主页：头像、昵称、关注按钮、TA 发过的帖子
///
/// 以前首页点作者名 / 头像没有任何反应，等于看不到别人的主页。
class UserProfilePage extends StatefulWidget {
  final String authorId;
  final String authorName;
  final String? avatar;

  const UserProfilePage({
    super.key,
    required this.authorId,
    required this.authorName,
    this.avatar,
  });

  @override
  State<UserProfilePage> createState() => _UserProfilePageState();
}

class _UserProfilePageState extends State<UserProfilePage> {
  bool _busy = false;
  Map<String, dynamic> _remote = const {};
  String _cover = '';

  @override
  void initState() {
    super.initState();
    _loadUser();
  }

  /// 拉一次对方资料：封面、简介、粉丝数都在这儿，帖子列表里拿不到
  Future<void> _loadUser() async {
    if (!ApiClient.instance.online || widget.authorId.isEmpty) return;
    try {
      final data = await ApiClient.instance.get('/api/users/${widget.authorId}');
      final user = data['user'];
      if (!mounted || user is! Map) return;
      setState(() {
        _remote = Map<String, dynamic>.from(user);
        _cover = (user['cover'] ?? '').toString().trim();
      });
    } catch (_) {}
  }

  String get _displayName {
    final n = (_remote['nickname'] ?? '').toString().trim();
    return n.isNotEmpty ? n : widget.authorName;
  }

  Future<void> _toggleFollow() async {
    if (_busy) return;
    setState(() => _busy = true);
    final follow = ListenableProvider.of(context).follow;
    final following =
        await follow.toggle(authorId: widget.authorId, authorName: widget.authorName);
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(following ? '已关注 ${widget.authorName}' : '已取消关注')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final me = provider.auth.remoteUser?.nickname ??
        provider.auth.currentAccount?.nickname ??
        '';
    final isMe = me.isNotEmpty && me == widget.authorName;
    final following = provider.follow.isFollowing(widget.authorId, widget.authorName);

    final posts = provider.posts.posts
        .where((p) =>
            (widget.authorId.isNotEmpty && p.authorId == widget.authorId) ||
            p.authorName == widget.authorName)
        .toList();
    final avatar = widget.avatar?.isNotEmpty == true
        ? widget.avatar!
        : (posts.isNotEmpty ? posts.first.authorAvatar : '');

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(widget.authorName)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
        children: [
          // 用户信息卡片：封面打底，头像压在下沿，下面接昵称/简介/数据
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 104,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_cover.isEmpty)
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: AppColors.backgroundGradient,
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                        )
                      else
                        AppImage(path: _cover, fit: BoxFit.cover),
                      if (_cover.isNotEmpty)
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [Color(0x14000000), Color(0x66000000)],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Transform.translate(
                  offset: const Offset(0, -26),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: Theme.of(context).colorScheme.surface,
                            shape: BoxShape.circle,
                          ),
                          child: ClipOval(
                            child: AppImage(
                              path: avatar,
                              width: 58,
                              height: 58,
                              fit: BoxFit.cover,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${_remote['followers'] ?? 0} 粉丝 · ${posts.length} 条帖子',
                                  style: const TextStyle(fontSize: 12, color: AppColors.textHint),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (!isMe)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: GestureDetector(
                              onTap: _busy ? null : _toggleFollow,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                                decoration: BoxDecoration(
                                  color: following ? Theme.of(context).colorScheme.surface : AppColors.primary,
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: following ? AppColors.primarySoft : AppColors.primary,
                                  ),
                                ),
                                child: Text(
                                  following ? '已关注' : '关注',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: following ? AppColors.primary : AppColors.card(context),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if ((_remote['bio'] ?? '').toString().trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
                    child: Text(
                      '${_remote['bio']}',
                      style: const TextStyle(fontSize: 12.5, height: 1.5, color: AppColors.textHint),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Text(
            'TA 的帖子',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          if (posts.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Text(
                'TA 还没有发过帖子',
                style: TextStyle(fontSize: 13, color: AppColors.textHint),
              ),
            )
          else
            ...posts.map((p) => _UserPostTile(post: p)),
        ],
      ),
    );
  }
}

class _UserPostTile extends StatelessWidget {
  final Post post;

  const _UserPostTile({required this.post});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(color: Color(0x14D98A90), blurRadius: 10, offset: Offset(0, 4)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              post.content,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            if (post.images.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 86,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: post.images.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, i) => AppImage(
                    path: post.images[i],
                    width: 86,
                    height: 86,
                    radius: 10,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  post.timeText,
                  style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                ),
                const Spacer(),
                Icon(Icons.favorite_border,
                    size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(width: 3),
                Text(
                  '${ListenableProvider.of(context).posts.likesOf(post)}',
                    style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(width: 10),
                Icon(Icons.chat_bubble_outline,
                    size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(width: 3),
                Text('${post.comments}',
                    style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
