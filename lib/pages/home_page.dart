import 'package:flutter/material.dart';

import '../data/album_data.dart';
import '../data/user_album_store.dart';
import '../main.dart';
import '../models/album.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'album_detail_page.dart';
import 'compose_album_page.dart';
import 'search_page.dart';
import 'video_page.dart';

/// 首页 · 专辑时间轴（含用户投稿的专辑数据）
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Future<void> _openCompose() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ComposeAlbumPage()),
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final userAlbums = (provider.userAlbums as UserAlbumStore).albums;
    final albums = AlbumData.byYear;

    return Scaffold(
      appBar: AppBar(
        title: const Text('专辑博物馆'),
        actions: [
          IconButton(
            tooltip: '全局搜索',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SearchPage()),
            ),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.paddingPage,
            vertical: AppSpacing.gapMedium,
          ),
          children: [
            // 顶部拼贴图
            ClipRRect(
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              child: SizedBox(
                height: 190,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const AppImage(
                      path: 'assets/banners/eras_collage.jpg',
                      fit: BoxFit.cover,
                    ),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black54],
                          stops: [0.45, 1.0],
                        ),
                      ),
                    ),
                    Positioned(
                      left: AppSpacing.paddingCard,
                      right: AppSpacing.paddingCard,
                      bottom: AppSpacing.paddingCard,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Text(
                            'Hi, Swifties',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '2006 – 2026 · 专辑博物馆',
                            style: TextStyle(color: Colors.white70, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.gapCard),
            // 视频馆入口
            InkWell(
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const VideoPage()),
              ),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.paddingCard),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, Color(0xFFF4A6C6)],
                  ),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  boxShadow: AppSpacing.cardShadow,
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.play_arrow, color: Colors.white),
                    ),
                    const SizedBox(width: AppSpacing.gapSmall),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '视频馆',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'MV · 巡演现场 · 访谈 · 幕后纪录',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.white),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.gapCard),
            // 板块标题 + 投稿入口
            Row(
              children: [
                Text('专辑时间轴', style: AppTextStyles.titleCardStyle(context)),
                const Spacer(),
                TextButton.icon(
                  onPressed: _openCompose,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('投稿专辑'),
                ),
              ],
            ),
            // 用户投稿
            if (userAlbums.isNotEmpty) ...[
              for (final ua in userAlbums)
                _AlbumTimelineCard(
                  album: ua.toAlbum(),
                  badge: '投稿',
                  onLongPress: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (_) => AlertDialog(
                        title: const Text('删除这条投稿？'),
                        content: Text('《${ua.title}》会从专辑列表里移除。'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            child: const Text('取消'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: const Text('删除'),
                          ),
                        ],
                      ),
                    );
                    if (ok == true) {
                      await provider.userAlbums.removeAlbum(ua.id);
                      if (mounted) setState(() {});
                    }
                  },
                ),
            ],
            for (final album in albums) _AlbumTimelineCard(album: album),
          ],
        ),
      ),
    );
  }
}

class _AlbumTimelineCard extends StatelessWidget {
  final Album album;
  final String? badge;
  final VoidCallback? onLongPress;

  const _AlbumTimelineCard({
    required this.album,
    this.badge,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => AlbumDetailPage(album: album)),
      ),
      onLongPress: onLongPress,
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.gapCard),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          boxShadow: AppSpacing.cardShadow,
        ),
        child: ListTile(
          leading: AppImage(
            path: album.coverAsset,
            width: 52,
            height: 52,
            radius: AppSpacing.radiusImage,
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  album.title,
                  style: AppTextStyles.titleCardStyle(context),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badge!,
                    style: TextStyle(
                      fontSize: 10,
                      color: Theme.of(context).colorScheme.onPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: Text(
            '${album.year} · ${album.type.label}',
            style: AppTextStyles.captionStyle(context),
          ),
          trailing: Icon(
            Icons.chevron_right,
            color: Theme.of(context).colorScheme.outline,
          ),
        ),
      ),
    );
  }
}
