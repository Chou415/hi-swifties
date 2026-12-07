import 'package:flutter/material.dart';

import '../data/album_data.dart';
import '../models/album.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 歌单墙：站内只做索引与展示，真正的播放在官方平台完成。
/// 不解析、不代理、不缓存任何受版权保护的音频。
class SongWallPage extends StatefulWidget {
  const SongWallPage({super.key});

  @override
  State<SongWallPage> createState() => _SongWallPageState();
}

class _SongWallPageState extends State<SongWallPage> {
  String _query = '';
  String _albumId = 'all';

  List<Album> get _albums => AlbumData.albums;

  List<(Album, Track)> get _rows {
    final q = _query.trim().toLowerCase();
    final rows = <(Album, Track)>[];
    for (final album in _albums) {
      if (_albumId != 'all' && album.id != _albumId) continue;
      for (final t in album.tracks) {
        if (q.isNotEmpty && !t.name.toLowerCase().contains(q)) continue;
        rows.add((album, t));
      }
    }
    return rows;
  }

  void _openSheet(Album album, Track track) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _PlaySheet(album: album, track: track),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('歌单墙')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded,
                      size: 19, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      onChanged: (v) => setState(() => _query = v),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: '搜歌名，比如 Love Story',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _Chip(
                  label: '全部',
                  active: _albumId == 'all',
                  onTap: () => setState(() => _albumId = 'all'),
                ),
                for (final a in _albums)
                  _Chip(
                    label: a.title,
                    active: _albumId == a.id,
                    onTap: () => setState(() => _albumId = a.id),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                Text(
                  '${rows.length} 首 · 共 ${_albums.length} 张专辑',
                  style: TextStyle(fontSize: 11.5, color: scheme.outline),
                ),
                const Spacer(),
                Text(
                  '点开去官方平台试听',
                  style: TextStyle(fontSize: 11.5, color: scheme.outline),
                ),
              ],
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? Center(
                    child: Text(
                      '没找到这首歌，换个关键词试试',
                      style: TextStyle(color: scheme.outline, fontSize: 13),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final (album, track) = rows[i];
                      return _SongTile(
                        album: album,
                        track: track,
                        onTap: () => _openSheet(album, track),
                      );
                    },
                  ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            color: AppColors.card(context),
            child: Text(
              '本页只做歌单索引，播放在 QQ 音乐 / 网易云音乐 / Apple Music 完成，音源版权归各平台。',
              style: TextStyle(fontSize: 10.5, height: 1.4, color: scheme.outline),
            ),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _Chip({required this.label, required this.active, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? AppColors.primary : AppColors.card(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: active
                  ? AppColors.primary
                  : Theme.of(context)
                      .dividerColor
                      .withValues(alpha: 0.35),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? Colors.white : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _SongTile extends StatelessWidget {
  final Album album;
  final Track track;
  final VoidCallback onTap;

  const _SongTile({
    required this.album,
    required this.track,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                album.coverAsset,
                width: 46,
                height: 46,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  width: 46,
                  height: 46,
                  color: AppColors.primaryLight,
                  child: const Icon(Icons.album_rounded,
                      size: 22, color: AppColors.primary),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${album.title} · ${album.year} · ${track.duration}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            Icon(Icons.play_circle_outline_rounded,
                size: 24, color: AppColors.primary.withValues(alpha: 0.9)),
          ],
        ),
      ),
    );
  }
}

/// 三平台跳转：搜索词用「Taylor Swift + 歌名」，落到官方搜索页
class _PlaySheet extends StatelessWidget {
  final Album album;
  final Track track;

  const _PlaySheet({required this.album, required this.track});

  String get _term => 'Taylor Swift ${track.name}';

  Future<void> _jump(BuildContext context, String url, String name) async {
    Navigator.of(context).pop();
    final ok = await NativeBridge.openUrl(url);
    if (!ok) return;
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('正在 $name 打开搜索结果')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final q = Uri.encodeComponent(_term);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.sheet(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
      ),
      padding: EdgeInsets.fromLTRB(18, 16, 18, 16 + MediaQuery.paddingOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            track.name,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${album.title} · ${album.year}',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          _PlatformRow(
            label: 'QQ 音乐试听',
            color: const Color(0xFF31C27C),
            url: 'https://y.qq.com/n/ryqq/search?w=$q',
            onTap: (u) => _jump(context, u, 'QQ 音乐'),
          ),
          const SizedBox(height: 10),
          _PlatformRow(
            label: '网易云音乐试听',
            color: const Color(0xFFE60026),
            url: 'https://music.163.com/#/search/m/?s=$q&type=1',
            onTap: (u) => _jump(context, u, '网易云音乐'),
          ),
          const SizedBox(height: 10),
          _PlatformRow(
            label: 'Apple Music 试听',
            color: const Color(0xFFFA243C),
            url: 'https://music.apple.com/cn/search?term=$q',
            onTap: (u) => _jump(context, u, 'Apple Music'),
          ),
          const SizedBox(height: 14),
          Text(
            '站内不缓存音频，版权归各平台所有。',
            style: TextStyle(fontSize: 10.5, color: scheme.outline),
          ),
        ],
      ),
    );
  }
}

class _PlatformRow extends StatelessWidget {
  final String label;
  final Color color;
  final String url;
  final void Function(String) onTap;

  const _PlatformRow({
    required this.label,
    required this.color,
    required this.url,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => onTap(url),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              child: const Icon(Icons.music_note_rounded,
                  size: 15, color: Colors.white),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            Icon(Icons.arrow_outward_rounded, size: 18, color: color),
          ],
        ),
      ),
    );
  }
}
