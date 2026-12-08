import 'package:flutter/material.dart';

import '../data/draft_store.dart';
import '../main.dart';
import '../models/post.dart';
import '../models/video_item.dart';
import '../theme/app_colors.dart';
import '../utils/video_url.dart';
import '../widgets/app_image.dart';
import '../widgets/ui_kit.dart';
import 'compose_post_page.dart';
import 'post_detail_page.dart';
import 'video_edit_page.dart';
import 'video_feed_page.dart';

/// 我的 → 稿件管理：本地草稿箱（可继续编辑 / 删除）+ 我已发布到社区的帖子和视频（只能删）。
class ManageManuscriptsPage extends StatefulWidget {
  const ManageManuscriptsPage({super.key});

  @override
  State<ManageManuscriptsPage> createState() => _ManageManuscriptsPageState();
}

class _ManageManuscriptsPageState extends State<ManageManuscriptsPage> {
  List<DraftItem> _drafts = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reloadDrafts();
  }

  Future<void> _reloadDrafts() async {
    final posts = await DraftStore.instance.posts();
    final videos = await DraftStore.instance.videos();
    if (!mounted) return;
    setState(() {
      _drafts = [...posts, ...videos]
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      _loading = false;
    });
  }

  String _fmtTime(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${t.month}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _openDraftEditor(DraftItem draft) async {
    final page = draft.kind == 'post'
        ? ComposePostPage(draft: draft)
        : VideoEditPage(draft: draft);
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) _reloadDrafts();
  }

  Future<void> _confirmDeleteDraft(DraftItem draft) async {
    final ok = await _confirm(
      title: '删除这条草稿？',
      desc: draft.kind == 'post' ? '帖子草稿删掉后就找不回来了' : '视频草稿删掉后就找不回来了',
    );
    if (!ok) return;
    await DraftStore.instance.deleteDraft(draft.id);
    if (!mounted) return;
    _toast('草稿已删除');
    _reloadDrafts();
  }

  Future<void> _deleteMyPost(Post post) async {
    final ok = await _confirm(
      title: '删除这条帖子？',
      desc: '删除后社区里就看不到了，评论也会一起清掉',
    );
    if (!ok) return;
    final provider = ListenableProvider.of(context);
    try {
      await provider.posts.deleteMyPost(post.id);
      if (!mounted) return;
      _toast('帖子已删除');
      setState(() {});
    } catch (e) {
      _toast('删除失败：$e');
    }
  }

  Future<void> _deleteMyVideo(VideoItem video) async {
    final ok = await _confirm(
      title: '删除这条视频？',
      desc: '删除后社区里就看不到了',
    );
    if (!ok) return;
    final provider = ListenableProvider.of(context);
    try {
      await provider.videos.deleteMyVideo(video.id);
      if (!mounted) return;
      _toast('视频已删除');
      setState(() {});
    } catch (e) {
      _toast('删除失败：$e');
    }
  }

  Future<bool> _confirm({required String title, required String desc}) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(desc),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('再想想'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFD9534F)),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    return result == true;
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final auth = provider.auth;
    final account = auth.currentAccount;
    final remote = auth.remoteUser;

    final meId = remote?.userId ?? '';
    final meEmail = account?.email ?? remote?.email ?? '';
    final meNick = remote?.nickname ?? account?.nickname ?? '';

    bool minePost(Post p) =>
        p.authorId == meId || p.authorId == meEmail || p.authorName == meNick;
    bool mineVideo(VideoItem v) =>
        v.authorId == meId || v.authorId == meEmail || v.authorName == meNick;

    final myPosts = provider.posts.posts.where(minePost).toList();
    final myVideos = provider.videos.items.where(mineVideo).toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('稿件管理')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _SectionTitle(
            icon: Icons.drafts_outlined,
            title: '草稿箱',
            trailing: '${_drafts.length} 条',
          ),
          const SizedBox(height: 10),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 28),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_drafts.isEmpty)
            _Empty(
              icon: Icons.inbox_outlined,
              text: '还没有草稿\n写帖子或投稿时点右上角「草稿」，就能先存在这里',
            )
          else
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              radius: 18,
              child: Column(
                children: [
                  for (final d in _drafts)
                    _DraftTile(
                      draft: d,
                      time: _fmtTime(d.updatedAt),
                      onEdit: () => _openDraftEditor(d),
                      onDelete: () => _confirmDeleteDraft(d),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 22),
          _SectionTitle(
            icon: Icons.publish_outlined,
            title: '我发布的',
            trailing: '${myPosts.length + myVideos.length} 条',
          ),
          const SizedBox(height: 10),
          if (myPosts.isEmpty && myVideos.isEmpty)
            _Empty(
              icon: Icons.upload_outlined,
              text: '还没有发到社区的帖子或视频',
            )
          else
            SoftCard(
              padding: const EdgeInsets.symmetric(vertical: 4),
              radius: 18,
              child: Column(
                children: [
                  for (final p in myPosts)
                    _PublishedPostTile(
                      post: p,
                      onOpen: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => PostDetailPage(post: p))),
                      onDelete: () => _deleteMyPost(p),
                    ),
                  for (final v in myVideos)
                    _PublishedVideoTile(
                      video: v,
                      onOpen: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => VideoFeedPage(
                            videos: provider.videos.items,
                            initialIndex: provider.videos.items.indexOf(v),
                          ),
                        ),
                      ),
                      onDelete: () => _deleteMyVideo(v),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final IconData icon;
  final String title;
  final String trailing;

  const _SectionTitle({
    required this.icon,
    required this.title,
    required this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.primarySoft),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurface),
        ),
        const Spacer(),
        Text(trailing, style: const TextStyle(fontSize: 12, color: AppColors.textHint)),
      ],
    );
  }
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Empty({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 30),
      child: Column(
        children: [
          Icon(icon, size: 34, color: AppColors.textHint),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.textHint, height: 1.6),
          ),
        ],
      ),
    );
  }
}

class _DraftTile extends StatelessWidget {
  final DraftItem draft;
  final String time;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _DraftTile({
    required this.draft,
    required this.time,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isPost = draft.kind == 'post';
    final chip = isPost ? '帖子' : '视频';
    return InkWell(
      onTap: onEdit,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: draft.images.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AppImage(path: draft.images.first),
                    )
                  : Icon(
                      isPost ? Icons.article_outlined : Icons.videocam_outlined,
                      size: 20,
                      color: AppColors.primary,
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    draft.title.isEmpty ? '未命名' : draft.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(chip, style: const TextStyle(fontSize: 11, color: AppColors.primary)),
                      const SizedBox(width: 8),
                      Text(time, style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 19),
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              tooltip: '继续编辑',
            ),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 19),
              color: const Color(0xFFD9534F),
              tooltip: '删除草稿',
            ),
          ],
        ),
      ),
    );
  }
}

class _PublishedPostTile extends StatelessWidget {
  final Post post;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _PublishedPostTile({
    required this.post,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: post.images.isNotEmpty
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: AppImage(path: post.images.first),
                    )
                  : const Icon(Icons.article_outlined, size: 20, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    post.content.isEmpty ? '未命名帖子' : post.content,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '帖子 · ${post.tag ?? '未分类'}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 19),
              color: const Color(0xFFD9534F),
              tooltip: '删除帖子',
            ),
          ],
        ),
      ),
    );
  }
}

class _PublishedVideoTile extends StatelessWidget {
  final VideoItem video;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  const _PublishedVideoTile({
    required this.video,
    required this.onOpen,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(12),
              ),
              child: () {
                final cover = effectiveVideoCover(
                  coverAsset: video.coverAsset,
                  url: video.url,
                );
                return cover.isEmpty
                    ? const Icon(Icons.videocam_outlined, size: 20, color: AppColors.primary)
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AppImage(path: cover),
                      );
              }(),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title.isEmpty ? '未命名视频' : video.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '视频 · ${video.type.label}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textHint),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 19),
              color: const Color(0xFFD9534F),
              tooltip: '删除视频',
            ),
          ],
        ),
      ),
    );
  }
}
