import 'package:flutter/material.dart';

import '../data/album_intros.dart';
import '../data/favorite_store.dart';
import '../data/local_record_store.dart';
import '../main.dart';
import '../models/album.dart';
import '../services/music_link.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'track_detail_page.dart';

/// 唱片详情页：封面 + 专辑介绍 + 必听曲目 + 网易云音乐入口
class AlbumDetailPage extends StatefulWidget {
  final Album album;

  const AlbumDetailPage({super.key, required this.album});

  @override
  State<AlbumDetailPage> createState() => _AlbumDetailPageState();
}

class _AlbumDetailPageState extends State<AlbumDetailPage> {
  bool _inited = false;
  bool _isFav = false;

  Album get album => widget.album;

  /// 网易云音乐专辑搜索地址（打开 App 或浏览器）
  String get _neteaseUrl {
    final keyword = '${album.title} Taylor Swift';
    return 'https://music.163.com/#/search/m/?s=${Uri.encodeComponent(keyword)}&type=10';
  }

  Future<void> _toggleFavorite(FavoriteStore store) async {
    await store.toggle(album.id);
    final nowFav = store.isFavorite(album.id);
    if (nowFav) {
      await ListenableProvider.of(context).user.addPoints(2, '收藏专辑');
    }
    if (!mounted) return;
    setState(() => _isFav = nowFav);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(nowFav ? '已收藏，积分 +2' : '已取消收藏')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final store = provider.store as FavoriteStore;
    final records = provider.records as LocalRecordStore;
    final intro = AlbumIntros.of(album.id);

    if (!_inited) {
      _inited = true;
      _isFav = store.isFavorite(album.id);
      // 进入详情即写入浏览历史并记一次浏览流量
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await records.addHistory(HistoryRecord(
          albumId: album.id,
          title: album.title,
          time: DateTime.now().toString(),
        ));
        await provider.user.recordView();
      });
    }
    final isFav = _isFav;

    return Scaffold(
      appBar: AppBar(title: Text(album.title)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          // 封面
          Center(
            child: AppImage(
              path: album.coverAsset,
              width: 220,
              height: 220,
              radius: AppSpacing.radiusCard,
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Text(album.title, style: AppTextStyles.titleLargeStyle(context)),
          if (album.titleZh != null) ...[
            const SizedBox(height: 2),
            Text(album.titleZh!, style: AppTextStyles.captionStyle(context)),
          ],
          const SizedBox(height: AppSpacing.gapSmall),
          Text(
            '${album.year} · ${album.type.label}'
            '${album.genre != null ? ' · ${album.genre}' : ''}'
            '${album.runtime != null ? ' · ${album.runtime}' : ''}',
            style: AppTextStyles.captionStyle(context),
          ),
          const SizedBox(height: AppSpacing.gapMedium),

          // 网易云音乐入口
          _NeteaseCard(onTap: () => NativeBridge.openUrl(_neteaseUrl)),
          const SizedBox(height: AppSpacing.gapMedium),

          // 专辑介绍
          if (intro != null) ...[
            Text('专辑介绍', style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: AppSpacing.gapSmall),
            Text(
              intro.intro,
              style: AppTextStyles.bodyStyle(context).copyWith(height: 1.7),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            Text('必听曲目', style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: AppSpacing.gapSmall),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: intro.mustListen
                  .map(
                    (t) => Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                      ),
                      child: Text(
                        t,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
          ] else if (album.background != null) ...[
            Text('专辑介绍', style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: AppSpacing.gapSmall),
            Text(album.background!, style: AppTextStyles.bodyStyle(context)),
            const SizedBox(height: AppSpacing.gapMedium),
          ],

          // 曲目列表
          if (album.tracks.isNotEmpty) ...[
            Text('曲目列表', style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: AppSpacing.gapSmall),
            ...album.tracks.map((t) => ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Text('${t.order}'),
                  title: Text(t.name, style: AppTextStyles.bodyStyle(context)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t.duration, style: AppTextStyles.captionStyle(context)),
                      const SizedBox(width: 4),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: '去正版平台听',
                        icon: Icon(Icons.play_circle_outline,
                            size: 20, color: Theme.of(context).colorScheme.primary),
                        onPressed: () => MusicLink.showPlatformSheet(
                          context,
                          track: t.name,
                          album: album.title,
                        ),
                      ),
                    ],
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          TrackDetailPage(album: album, track: t),
                    ),
                  ),
                )),
            const SizedBox(height: AppSpacing.gapMedium),
          ],

          if (album.producers != null) ...[
            Text('制作阵容', style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: AppSpacing.gapSmall),
            Text(album.producers!, style: AppTextStyles.bodyStyle(context)),
            const SizedBox(height: AppSpacing.gapMedium),
          ],
          if (album.chartNote != null) ...[
            Text('榜单成绩', style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: AppSpacing.gapSmall),
            Text(album.chartNote!, style: AppTextStyles.bodyStyle(context)),
          ],
          const SizedBox(height: AppSpacing.gapMedium),
        ],
      ),
      bottomNavigationBar: BottomAppBar(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              onPressed: () => _toggleFavorite(store),
              icon: Icon(
                isFav ? Icons.bookmark : Icons.bookmark_outline,
                color: isFav
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outline,
              ),
            ),
            IconButton(
              tooltip: '网易云音乐',
              onPressed: () => MusicLink.openNetease('${album.title} Taylor Swift'),
              icon: const Icon(Icons.forum_outlined),
              color: Theme.of(context).colorScheme.outline,
            ),
            ElevatedButton.icon(
              onPressed: () => MusicLink.openQQ('${album.title} Taylor Swift'),
              icon: const Icon(Icons.play_arrow, size: 18),
              label: const Text('在 QQ 音乐收听'),
            ),
          ],
        ),
      ),
    );
  }
}

/// 网易云音乐跳转卡片
class _NeteaseCard extends StatelessWidget {
  final VoidCallback onTap;

  const _NeteaseCard({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.paddingCard),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          boxShadow: AppSpacing.cardShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: const BoxDecoration(
                color: Color(0xFFE60026),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.music_note, color: Colors.white, size: 22),
            ),
            const SizedBox(width: AppSpacing.gapSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('网易云音乐', style: AppTextStyles.titleCardStyle(context)),
                  const SizedBox(height: 2),
                  Text(
                    '查看专辑介绍与完整曲目',
                    style: AppTextStyles.captionStyle(context),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.open_in_new,
              size: 18,
              color: Theme.of(context).colorScheme.outline,
            ),
          ],
        ),
      ),
    );
  }
}
