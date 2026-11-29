import 'package:flutter/material.dart';

import '../data/album_data.dart';
import '../data/local_record_store.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'album_detail_page.dart';

/// 浏览历史
class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final records = ListenableProvider.of(context).records as LocalRecordStore;
    final list = records.historyRecords;

    return Scaffold(
      appBar: AppBar(
        title: Text('浏览历史（${list.length}）'),
        actions: [
          if (list.isNotEmpty)
            TextButton(
              onPressed: () => records.clearHistory(),
              child: const Text('清空'),
            ),
        ],
      ),
      body: list.isEmpty
          ? _EmptyHint(
              icon: Icons.history,
              text: '还没有浏览过专辑\n去首页点开一张唱片试试',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.paddingPage),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = list[i];
                final album = AlbumData.byId(r.albumId);
                return ListTile(
                  tileColor: Theme.of(context).cardTheme.color,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  leading: SizedBox(
                    width: 44,
                    height: 44,
                    child: AppImage(
                      path: album?.coverAsset,
                      radius: 8,
                    ),
                  ),
                  title: Text(r.title, style: AppTextStyles.bodyStyle(context)),
                  subtitle: Text(
                    _formatTime(r.time),
                    style: AppTextStyles.captionStyle(context),
                  ),
                  trailing: album == null
                      ? null
                      : Icon(
                          Icons.chevron_right,
                          color: Theme.of(context).colorScheme.outline,
                        ),
                  onTap: album == null
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AlbumDetailPage(album: album),
                            ),
                          ),
                );
              },
            ),
    );
  }
}

/// 听歌记录
class ListenRecordsPage extends StatelessWidget {
  const ListenRecordsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final records = ListenableProvider.of(context).records as LocalRecordStore;
    final list = records.listenRecords;

    return Scaffold(
      appBar: AppBar(
        title: Text('听歌记录（${list.length}）'),
        actions: [
          if (list.isNotEmpty)
            TextButton(
              onPressed: () => records.clearListen(),
              child: const Text('清空'),
            ),
        ],
      ),
      body: list.isEmpty
          ? _EmptyHint(
              icon: Icons.headphones_outlined,
              text: '还没有听歌记录\n在专辑里点「去网易云收听」后会记在这里',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.paddingPage),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final r = list[i];
                final album = AlbumData.byId(r.albumId);
                return ListTile(
                  tileColor: Theme.of(context).cardTheme.color,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  leading: SizedBox(
                    width: 44,
                    height: 44,
                    child: AppImage(path: album?.coverAsset, radius: 8),
                  ),
                  title: Text(r.title, style: AppTextStyles.bodyStyle(context)),
                  subtitle: Text(
                    _formatTime(r.time),
                    style: AppTextStyles.captionStyle(context),
                  ),
                  onTap: album == null
                      ? null
                      : () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => AlbumDetailPage(album: album),
                            ),
                          ),
                );
              },
            ),
    );
  }
}

/// 心愿单周边
class WishlistPage extends StatelessWidget {
  const WishlistPage({super.key});

  @override
  Widget build(BuildContext context) {
    final records = ListenableProvider.of(context).records as LocalRecordStore;
    final list = records.wishlist;

    return Scaffold(
      appBar: AppBar(title: Text('心愿单周边（${list.length}）')),
      body: list.isEmpty
          ? _EmptyHint(
              icon: Icons.card_giftcard_outlined,
              text: '心愿单还是空的\n想收的黑胶、周边都可以记在这里',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.paddingPage),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final item = list[i];
                return ListTile(
                  tileColor: Theme.of(context).cardTheme.color,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  leading: SizedBox(
                    width: 44,
                    height: 44,
                    child: AppImage(path: item.coverAsset, radius: 8),
                  ),
                  title: Text(item.name, style: AppTextStyles.bodyStyle(context)),
                  subtitle: Text(
                    item.note.isEmpty ? '待补货' : item.note,
                    style: AppTextStyles.captionStyle(context),
                  ),
                  trailing: item.price == null
                      ? null
                      : Text(
                          item.price!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                  onLongPress: () => records.removeWishlist(item.id),
                );
              },
            ),
    );
  }
}

class _EmptyHint extends StatelessWidget {
  final IconData icon;
  final String text;

  const _EmptyHint({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}

String _formatTime(String raw) {
  final d = DateTime.tryParse(raw);
  if (d == null) return raw;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}:${two(d.minute)}';
}

