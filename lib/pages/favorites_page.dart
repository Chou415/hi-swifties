import 'package:flutter/material.dart';

import '../data/favorite_store.dart';
import '../main.dart';
import '../models/album.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'album_detail_page.dart';

/// 我的收藏：专辑网格
class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final favorites = (ListenableProvider.of(context).store as FavoriteStore).favorites;

    return Scaffold(
      appBar: AppBar(title: Text('我的收藏（${favorites.length}）')),
      body: favorites.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.bookmark_border,
                      size: 48,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '还没有收藏专辑\n在专辑详情点书签就能收进来',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.captionStyle(context),
                    ),
                  ],
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(AppSpacing.paddingPage),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: AppSpacing.gapSmall,
                mainAxisSpacing: AppSpacing.gapSmall,
                childAspectRatio: 0.78,
              ),
              itemCount: favorites.length,
              itemBuilder: (context, i) => _FavoriteTile(album: favorites[i]),
            ),
    );
  }
}

class _FavoriteTile extends StatelessWidget {
  final Album album;

  const _FavoriteTile({required this.album});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => AlbumDetailPage(album: album)),
      ),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.gapSmall),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          boxShadow: AppSpacing.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: AppImage(
                path: album.coverAsset,
                radius: AppSpacing.radiusImage,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              album.title,
              style: AppTextStyles.bodyStyle(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              '${album.year} · ${album.type.label}',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}

