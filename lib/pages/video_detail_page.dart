import 'package:flutter/material.dart';

import '../main.dart';
import '../models/video_item.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 视频详情：封面、简介、话题、外链播放、同话题相关视频。
class VideoDetailPage extends StatelessWidget {
  final VideoItem video;

  const VideoDetailPage({super.key, required this.video});

  Future<void> _play(BuildContext context) async {
    final videos = ListenableProvider.of(context).videos;
    final url = videos.playUrl(video);
    final ok = await NativeBridge.openUrl(url);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? '已在外部应用打开播放' : '暂时打不开链接，请稍后再试'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final videos = ListenableProvider.of(context).videos;
    final related = videos.related(video);

    return Scaffold(
      appBar: AppBar(title: const Text('视频详情')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          // 封面 16:9 + 播放按钮
          AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius:
                      BorderRadius.circular(AppSpacing.radiusCard),
                  child: AppImage(
                    path: video.coverAsset,
                    fit: BoxFit.cover,
                  ),
                ),
                Center(
                  child: IconButton(
                    onPressed: () => _play(context),
                    icon: const CircleAvatar(
                      radius: 26,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.play_arrow,
                          color: Colors.white, size: 30),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          Text(
            video.title,
            style: AppTextStyles.titleLargeStyle(context),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                ),
                child: Text(
                  video.topicTag,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.primary),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${video.source} · ${video.date} · ${video.duration}',
                style: AppTextStyles.captionStyle(context),
              ),
            ],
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
                Text('简介', style: AppTextStyles.titleCardStyle(context)),
                const SizedBox(height: 6),
                Text(video.description,
                    style: AppTextStyles.bodyStyle(context)),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapMedium),
          FilledButton.icon(
            onPressed: () => _play(context),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              minimumSize: const Size.fromHeight(48),
            ),
            icon: const Icon(Icons.play_arrow, color: Colors.white),
            label: const Text('播放视频',
                style: TextStyle(color: Colors.white, fontSize: 16)),
          ),
          if (related.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.gapMedium),
            Text('同话题相关', style: AppTextStyles.titleCardStyle(context)),
            const SizedBox(height: AppSpacing.gapSmall),
            for (final r in related)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.gapSmall),
                child: _RelatedRow(video: r),
              ),
          ],
        ],
      ),
    );
  }
}

class _RelatedRow extends StatelessWidget {
  final VideoItem video;

  const _RelatedRow({required this.video});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => VideoDetailPage(video: video)),
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        ),
        child: Row(
          children: [
            AppImage(
              path: video.coverAsset,
              width: 96,
              height: 54,
              radius: AppSpacing.radiusImage,
            ),
            const SizedBox(width: AppSpacing.gapSmall),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    style: AppTextStyles.titleCardStyle(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${video.topicTag} · ${video.duration}',
                    style: AppTextStyles.captionStyle(context),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right,
                color: Theme.of(context).colorScheme.outline),
          ],
        ),
      ),
    );
  }
}
