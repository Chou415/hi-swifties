import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../data/follow_store.dart';
import '../data/social_api.dart';
import '../main.dart';
import '../models/post.dart';
import '../models/video_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import '../widgets/ui_kit.dart';
import '../widgets/video_card.dart';
import 'chat_page.dart';
import 'find_user_page.dart';
import 'post_detail_page.dart';
import 'video_feed_page.dart';

/// 关注页：已关注作者的最新动态 + 关注消息。
///
/// - 动态：视频与图文帖混排，只看已关注作者
/// - 消息：谁关注了我、关注的人发了什么
class FollowPage extends StatefulWidget {
  const FollowPage({super.key});

  @override
  State<FollowPage> createState() => _FollowPageState();
}

class _FollowPageState extends State<FollowPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this)
    ..addListener(_onTabChanged);

  /// 私信会话（消息 tab 顶部）
  List<DmConversation> _conversations = const [];
  bool _dmLoading = false;
  String? _dmError;

  bool get _loggedIn => (ApiClient.instance.token ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadConversations());
  }

  void _onTabChanged() {
    // 从动态切到消息时刷新一次会话，别停在旧数据
    if (_tab.index == 1 && !_tab.indexIsChanging) _loadConversations();
  }

  Future<void> _loadConversations() async {
    if (!_loggedIn || !mounted) return;
    setState(() {
      _dmLoading = true;
      _dmError = null;
    });
    try {
      final list = await SocialApi.conversations();
      if (!mounted) return;
      setState(() {
        _conversations = list;
        _dmLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _dmLoading = false;
        _dmError = e is ApiException ? e.message : '私信列表加载失败';
      });
    }
  }

  void _openFindUser() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const FindUserPage()))
        .then((_) {
      if (mounted) {
        setState(() {});
        _loadConversations();
      }
    });
  }

  void _openChat(DmConversation c) {
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => ChatPage(
            peerId: c.peerId,
            peerName: c.peerName,
            peerAvatar: c.peerAvatar,
          ),
        ))
        .then((_) {
      if (mounted) _loadConversations();
    });
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  void _openVideo(List<VideoItem> list, int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => VideoFeedPage(videos: list, initialIndex: index),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final follow = provider.follow;
    final videos = follow.videosOf(provider.videos.items);
    final posts = follow.postsOf(provider.posts.posts);
    final hasFollow = follow.follows.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: const Text('关注'),
        actions: [
          IconButton(
            tooltip: '找人 / 私信',
            onPressed: _openFindUser,
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
          RefreshIconAction(
            onRefresh: () async {
              await follow.refresh();
              await _loadConversations();
              if (mounted) setState(() {});
            },
          ),
          Stack(
            children: [
              IconButton(
                tooltip: '关注消息',
                onPressed: () => _tab.animateTo(1),
                icon: const Icon(Icons.notifications_none),
              ),
              if (follow.followers.isNotEmpty)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: const BoxDecoration(
                      color: AppColors.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${follow.followers.length}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          height: 1.2),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // 已关注作者
          if (hasFollow)
            SizedBox(
              height: 86,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.paddingPage, vertical: 12),
                itemCount: follow.follows.length,
                separatorBuilder: (_, __) => const SizedBox(width: 16),
                itemBuilder: (context, i) {
                  final f = follow.follows[i];
                  return Column(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        child: Text(
                          f.authorName.isNotEmpty
                              ? f.authorName.substring(0, 1)
                              : 'S',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        width: 54,
                        child: Text(
                          f.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.captionStyle(context),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          TabBar(
            controller: _tab,
            labelColor: AppColors.primary,
            indicatorColor: AppColors.primary,
            tabs: const [
              Tab(text: '动态'),
              Tab(text: '消息'),
            ],
          ),
          Expanded(
            child: TabBarView(
              controller: _tab,
              children: [
                _buildFeed(context, videos, posts, hasFollow),
                _buildMessages(context, follow, videos, posts),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeed(
    BuildContext context,
    List<VideoItem> videos,
    List<Post> posts,
    bool hasFollow,
  ) {
    if (!hasFollow) {
      return _Empty(
        icon: Icons.favorite_border,
        title: '还没关注任何人',
        hint: '在社区刷到喜欢的视频，点右侧头像的「+」就能关注；\n也可以按 Swiftie 号直接搜人',
        action: '搜人加好友',
        onTap: _openFindUser,
      );
    }
    if (videos.isEmpty && posts.isEmpty) {
      return const _Empty(
        icon: Icons.inbox_outlined,
        title: '关注的人还没有新动态',
        hint: '他们发视频或帖子后会出现在这里',
      );
    }

    // 视频优先，帖子垫后，保持时间线观感
    final total = videos.length + posts.length;
    return ListView.separated(
      padding: EdgeInsets.all(AppSpacing.paddingPage)
          .copyWith(bottom: bottomNavInset(context) + 8),
      itemCount: total,
      separatorBuilder: (_, __) => const SizedBox(height: AppSpacing.gapCard),
      itemBuilder: (context, i) {
        if (i < videos.length) {
          final v = videos[i];
          return VideoCard(
            video: v,
            likeCount: ListenableProvider.of(context).videos.likeCountOf(v),
            onTap: () => _openVideo(videos, i),
          );
        }
        return _MiniPost(post: posts[i - videos.length]);
      },
    );
  }

  Widget _buildMessages(
    BuildContext context,
    FollowStore follow,
    List<VideoItem> videos,
    List<Post> posts,
  ) {
    final followers = follow.followers;
    return ListView(
      padding: EdgeInsets.all(AppSpacing.paddingPage)
          .copyWith(bottom: bottomNavInset(context) + 8),
      children: [
        // ——— 私信 ———
        Row(
          children: [
            Text('私信', style: AppTextStyles.titleCardStyle(context)),
            const Spacer(),
            GestureDetector(
              onTap: _openFindUser,
              child: const Row(
                children: [
                  Icon(Icons.person_search_rounded,
                      size: 15, color: AppColors.primary),
                  SizedBox(width: 4),
                  Text(
                    '找人聊天',
                    style: TextStyle(fontSize: 12.5, color: AppColors.primary),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!_loggedIn)
          _DmHint(
            text: '登录后就能和站里的 Swiftie 私信',
            action: '去登录',
            onTap: _openFindUser,
          )
        else if (_dmLoading && _conversations.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else if (_dmError != null)
          _DmHint(text: _dmError!, action: '重试', onTap: _loadConversations)
        else if (_conversations.isEmpty)
          _DmHint(
            text: '还没有私信。搜个 Swiftie 号，打个招呼吧',
            action: '找人',
            onTap: _openFindUser,
          )
        else
          for (final c in _conversations) _ConversationTile(
            conversation: c,
            onTap: () => _openChat(c),
          ),
        const SizedBox(height: 18),
        if (followers.isEmpty)
          const _Empty(
            icon: Icons.notifications_none,
            title: '暂无消息',
            hint: '有人关注你、或你关注的人发新作品时，会在这里提醒',
          )
        else ...[
          Text('关注了我', style: AppTextStyles.titleCardStyle(context)),
          const SizedBox(height: 8),
          for (final f in followers)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    child: const Icon(Icons.person_add_alt_1, size: 16),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${f.authorName} 关注了你',
                      style: AppTextStyles.bodyStyle(context),
                    ),
                  ),
                  Text(f.time, style: AppTextStyles.captionStyle(context)),
                ],
              ),
            ),
        ],
        const SizedBox(height: 16),
        Text('订阅更新', style: AppTextStyles.titleCardStyle(context)),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          ),
          child: Text(
            '已关注 ${follow.follows.length} 位创作者 · '
            '共 ${videos.length} 条视频、${posts.length} 篇帖子更新',
            style: AppTextStyles.bodyStyle(context),
          ),
        ),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String title;
  final String hint;
  final String? action;
  final VoidCallback? onTap;

  const _Empty({
    required this.icon,
    required this.title,
    required this.hint,
    this.action,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: AppColors.primarySoft),
            const SizedBox(height: 12),
            Text(title, style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: 6),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: AppTextStyles.captionStyle(context),
            ),
            if (action != null) ...[
              const SizedBox(height: 16),
              GestureDetector(
                onTap: onTap,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    action!,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 私信区块的占位提示（未登录 / 空 / 出错）
class _DmHint extends StatelessWidget {
  const _DmHint({required this.text, required this.action, required this.onTap});

  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: const Color(0xFFF3E7E9)),
      ),
      child: Row(
        children: [
          const Icon(Icons.chat_bubble_outline_rounded,
              size: 18, color: AppColors.primarySoft),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppTextStyles.captionStyle(context),
            ),
          ),
          GestureDetector(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Text(
                action,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 一条私信会话
class _ConversationTile extends StatelessWidget {
  const _ConversationTile({required this.conversation, required this.onTap});

  final DmConversation conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(10, 9, 12, 9),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        ),
        child: Row(
          children: [
            ClipOval(
              child: c.peerAvatar.isEmpty
                  ? Container(
                      width: 42,
                      height: 42,
                      color: AppColors.primaryLight,
                      child: const Icon(Icons.person,
                          size: 22, color: AppColors.primary),
                    )
                  : AppImage(path: c.peerAvatar, width: 42, height: 42),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c.peerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${c.lastFromMe ? "我：" : ""}${c.lastText}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textHint),
                  ),
                ],
              ),
            ),
            if (c.unread > 0)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '${c.unread}',
                  style: const TextStyle(
                      fontSize: 10, color: Colors.white, height: 1.2),
                ),
              )
            else
              const Icon(Icons.chevron_right,
                  size: 18, color: Color(0xFFD9C7CB)),
          ],
        ),
      ),
    );
  }
}

/// 关注页里的帖子小卡
class _MiniPost extends StatelessWidget {
  final Post post;
  const _MiniPost({required this.post});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
      ),
      child: Container(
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
                  child: Text(
                    post.authorName.isNotEmpty
                        ? post.authorName.substring(0, 1)
                        : 'S',
                    style: TextStyle(
                        fontSize: 11,
                        color: Theme.of(context).colorScheme.primary),
                  ),
                ),
                const SizedBox(width: 8),
                Text(post.authorName,
                    style: AppTextStyles.titleCardStyle(context)),
                const Spacer(),
                Text(post.timeText, style: AppTextStyles.captionStyle(context)),
              ],
            ),
            const SizedBox(height: 8),
            Text(post.content,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.bodyStyle(context)),
            if (post.images.isNotEmpty) ...[
              const SizedBox(height: 8),
              AppImage(
                path: post.images.first,
                height: 130,
                radius: AppSpacing.radiusImage,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
