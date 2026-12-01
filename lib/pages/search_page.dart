import 'package:flutter/material.dart';

import '../data/album_data.dart';
import '../data/topic_utils.dart';
import '../main.dart';
import '../models/album.dart';
import '../models/news_item.dart';
import '../models/post.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'album_detail_page.dart';
import 'news_detail_page.dart';
import 'post_detail_page.dart';

/// 全局搜索：专辑 / 帖子 / 资讯 / 话题
class SearchPage extends StatefulWidget {
  const SearchPage({super.key});

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _hit(String? text) =>
      text != null && text.toLowerCase().contains(_query);

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final q = _query.trim().toLowerCase();

    final userAlbums = provider.userAlbums.albums.map((e) => e.toAlbum());
    final albums = <Album>[...AlbumData.byYear, ...userAlbums]
        .where((a) =>
            _hit(a.title.toLowerCase()) ||
            _hit(a.titleZh?.toLowerCase()) ||
            _hit(a.genre?.toLowerCase()) ||
            _hit(a.background?.toLowerCase()))
        .toList();

    final posts = provider.posts.posts
        .where((p) =>
            _hit(p.content.toLowerCase()) ||
            _hit(p.authorName.toLowerCase()) ||
            _hit(p.tag?.toLowerCase()))
        .toList();

    final news = provider.news.items
        .where((n) =>
            _hit(n.title.toLowerCase()) ||
            _hit(n.summary.toLowerCase()) ||
            _hit(n.source.toLowerCase()))
        .toList();

    final topics = TopicUtils.rank(provider.posts.posts)
        .where((t) => _hit(t.topic.toLowerCase()))
        .toList();

    final empty = q.isEmpty ||
        (albums.isEmpty && posts.isEmpty && news.isEmpty && topics.isEmpty);

    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: '搜专辑、歌曲、帖子、资讯、话题…',
            border: InputBorder.none,
            isDense: true,
          ),
          onChanged: (v) => setState(() => _query = v),
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              onPressed: () {
                _controller.clear();
                setState(() => _query = '');
              },
              icon: const Icon(Icons.close),
            ),
        ],
      ),
      body: q.isEmpty
          ? const Center(
              child: Text('输入关键词，跨专辑、社区、资讯一起搜'),
            )
          : empty
              ? Center(
                  child: Text('没找到和「$_query」相关的内容',
                      style: AppTextStyles.captionStyle(context)),
                )
              : ListView(
                  padding: const EdgeInsets.all(AppSpacing.paddingPage),
                  children: [
                    if (albums.isNotEmpty) ...[
                      _SectionTitle('专辑 · ${albums.length}'),
                      for (final a in albums) _AlbumRow(album: a),
                      const SizedBox(height: AppSpacing.gapSmall),
                    ],
                    if (posts.isNotEmpty) ...[
                      _SectionTitle('帖子 · ${posts.length}'),
                      for (final p in posts) _PostRow(post: p),
                      const SizedBox(height: AppSpacing.gapSmall),
                    ],
                    if (news.isNotEmpty) ...[
                      _SectionTitle('资讯 · ${news.length}'),
                      for (final n in news) _NewsRow(item: n),
                      const SizedBox(height: AppSpacing.gapSmall),
                    ],
                    if (topics.isNotEmpty) ...[
                      _SectionTitle('话题 · ${topics.length}'),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: topics
                            .map((t) => Chip(
                                  label: Text('#${t.topic} ${t.count}'),
                                  backgroundColor:
                                      Theme.of(context).colorScheme.primaryContainer,
                                ))
                            .toList(),
                      ),
                    ],
                  ],
                ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Text(text, style: AppTextStyles.titleCardStyle(context)),
    );
  }
}

class _AlbumRow extends StatelessWidget {
  final Album album;

  const _AlbumRow({required this.album});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AppImage(path: album.coverAsset, width: 48, height: 48, radius: 8),
      title: Text(album.title, style: AppTextStyles.bodyStyle(context)),
      subtitle: Text('${album.year} · ${album.type.label}',
          style: AppTextStyles.captionStyle(context)),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => AlbumDetailPage(album: album)),
      ),
    );
  }
}

class _PostRow extends StatelessWidget {
  final Post post;

  const _PostRow({required this.post});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
        child: Icon(Icons.person, color: Theme.of(context).colorScheme.primary),
      ),
      title: Text(
        post.content,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyles.bodyStyle(context),
      ),
      subtitle: Text(
        '${post.authorName} · ${post.timeText}${post.tag == null ? '' : ' · #${post.tag}'}',
        style: AppTextStyles.captionStyle(context),
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => PostDetailPage(post: post)),
      ),
    );
  }
}

class _NewsRow extends StatelessWidget {
  final NewsItem item;

  const _NewsRow({required this.item});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: AppImage(path: item.coverAsset, width: 48, height: 48, radius: 8),
      title: Text(item.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyles.bodyStyle(context)),
      subtitle: Text('${item.source} · ${item.date}',
          style: AppTextStyles.captionStyle(context)),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => NewsDetailPage(item: item)),
      ),
    );
  }
}
