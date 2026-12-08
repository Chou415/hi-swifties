import 'package:flutter/material.dart';

import '../models/video_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/video_url.dart';
import 'adaptive_photo.dart';

/// 社区信息流里的视频卡片。
///
/// 小红书式：封面为主，左上角话题，左下播放量与时长，
/// 底部作者 + 标题 + 点赞数，点整卡进沉浸流。
class VideoCard extends StatelessWidget {
  final VideoItem video;
  final VoidCallback onTap;
  final int likeCount;

  const VideoCard({
    super.key,
    required this.video,
    required this.onTap,
    this.likeCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          boxShadow: AppSpacing.cardShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 封面：按封面真实比例显示，横屏视频不再被裁成竖条；
            // 没传封面时用服务端首帧截帧兜底
            Stack(
              children: [
                AdaptivePhoto(
                  path: effectiveVideoCover(
                    coverAsset: video.coverAsset,
                    url: video.url,
                  ),
                  fit: BoxFit.cover,
                  maxHeight: 460,
                  initialAspectRatio:
                      video.aspectRatio.clamp(0.75, 16 / 9).toDouble(),
                ),
                const Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x00000000), Color(0x8C000000)],
                        stops: [0.45, 1],
                      ),
                    ),
                  ),
                ),
                // 中央播放
                Center(
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.32),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white54),
                    ),
                    child: Icon(Icons.play_arrow_rounded,
                        color: Colors.white, size: 26),
                  ),
                ),
                // 话题
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      video.topicTag,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 11),
                    ),
                  ),
                ),
                // 时长
                Positioned(
                  right: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.black45,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      video.duration,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 10.5),
                    ),
                  ),
                ),
                // 播放量
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: Row(
                    children: [
                      const Icon(Icons.play_circle_outline,
                          color: Colors.white70, size: 14),
                      const SizedBox(width: 4),
                      Text(
                        '${video.playsText} 次播放',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 11,
                        backgroundColor:
                            Theme.of(context).colorScheme.primaryContainer,
                        child: Text(
                          video.authorName.isNotEmpty
                              ? video.authorName.substring(0, 1)
                              : 'S',
                          style: TextStyle(
                            fontSize: 10,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          video.authorName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.captionStyle(context),
                        ),
                      ),
                      const Icon(Icons.favorite_border, size: 14),
                      const SizedBox(width: 3),
                      Text('$likeCount',
                          style: AppTextStyles.captionStyle(context)),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
