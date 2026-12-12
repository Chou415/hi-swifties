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
import 'lover_house_page.dart';
import 'honors_page.dart';
import 'chart_page.dart';

/// 专辑博物馆 · 专辑时间轴（含用户投稿的专辑数据）
class AlbumMuseumPage extends StatefulWidget {
  const AlbumMuseumPage({super.key});

  @override
  State<AlbumMuseumPage> createState() => _AlbumMuseumPageState();
}

class _AlbumMuseumPageState extends State<AlbumMuseumPage> {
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
            // Lover House 3D 小屋入口
            GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const LoverHousePage()),
              ),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.paddingCard),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFFE5636E), Color(0xFFB565D8)],
                  ),
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33E5636E),
                      blurRadius: 18,
                      offset: Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Icon(Icons.cottage_rounded,
                          color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Lover House · 3D',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '走进粉色小屋，12 个时代房间',
                            style: TextStyle(color: Colors.white70, fontSize: 12.5),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios_rounded,
                        color: Colors.white, size: 16),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.gapCard),
            // 荣誉纪念日 + 榜单：博物馆的两个常设展厅
            Row(
              children: [
                Expanded(
                  child: _MuseumShortcut(
                    icon: Icons.emoji_events_outlined,
                    title: '荣誉纪念日',
                    subtitle: '生日 · 周年 · 荣誉墙',
                    color: const Color(0xFFD4A373),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const HonorsPage()),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MuseumShortcut(
                    icon: Icons.bar_chart_rounded,
                    title: '音乐榜单',
                    subtitle: '每周单曲 TOP 15',
                    color: AppColors.primary,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ChartPage()),
                    ),
                  ),
                ),
              ],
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

class _MuseumShortcut extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _MuseumShortcut({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.22)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 10),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(subtitle, style: AppTextStyles.captionStyle(context).copyWith(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

