import 'package:flutter/material.dart';

import '../main.dart';
import '../models/album.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 单曲详情页：曲目信息、单曲收藏、跳转网易云收听
class TrackDetailPage extends StatelessWidget {
  final Album album;
  final Track track;

  const TrackDetailPage({super.key, required this.album, required this.track});

  String get _neteaseUrl {
    final keyword = '${track.name} ${album.title} Taylor Swift';
    return 'https://music.163.com/#/search/m/?s=${Uri.encodeComponent(keyword)}&type=10';
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final tracks = provider.tracks;
    final fav = tracks.isFavorite(album.id, track.name);

    return Scaffold(
      appBar: AppBar(title: const Text('单曲详情')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          Center(
            child: AppImage(
              path: album.coverAsset,
              width: 200,
              height: 200,
              radius: AppSpacing.radiusCard,
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Center(
            child: Text(
              track.name,
              style: AppTextStyles.titleLargeStyle(context),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 6),
          Center(
            child: Text(
              '${album.title} · ${album.year} · ${track.duration}',
              style: AppTextStyles.captionStyle(context),
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Container(
            padding: const EdgeInsets.all(AppSpacing.paddingCard),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('所属专辑', style: AppTextStyles.titleCardStyle(context)),
                const SizedBox(height: 6),
                Text(
                  '${album.title}${album.titleZh == null ? '' : '（${album.titleZh}）'}',
                  style: AppTextStyles.bodyStyle(context),
                ),
                if (album.genre != null) ...[
                  const SizedBox(height: 4),
                  Text('曲风：${album.genre}', style: AppTextStyles.captionStyle(context)),
                ],
                if (album.background != null) ...[
                  const SizedBox(height: 8),
                  Text(album.background!, style: AppTextStyles.bodyStyle(context)),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    await tracks.toggle(album.id, track.name);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          tracks.isFavorite(album.id, track.name)
                              ? '已收藏这首单曲'
                              : '已取消收藏',
                        ),
                      ),
                    );
                  },
                  icon: Icon(fav ? Icons.bookmark : Icons.bookmark_outline),
                  label: Text(fav ? '已收藏单曲' : '收藏单曲'),
                ),
              ),
              const SizedBox(width: AppSpacing.gapSmall),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => NativeBridge.openUrl(_neteaseUrl),
                  icon: const Icon(Icons.play_arrow, size: 18),
                  label: const Text('去网易云收听'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Container(
            padding: const EdgeInsets.all(AppSpacing.paddingCard),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            ),
            child: Row(
              children: [
                const Icon(Icons.music_note, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '曲目序号：第 ${track.order} 首',
                    style: AppTextStyles.captionStyle(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
