import 'package:flutter/material.dart';

import '../main.dart';
import '../models/video_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'compose_video_page.dart';
import 'video_detail_page.dart';

/// 视频馆：MV / 现场 / 访谈 / 纪录，按话题筛选。
class VideoPage extends StatefulWidget {
  const VideoPage({super.key});

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  String? _topic;

  @override
  Widget build(BuildContext context) {
    final videos = ListenableProvider.of(context).videos;
    final list = videos.byTopic(_topic);
    final topics = videos.topics();

    return Scaffold(
      appBar: AppBar(
        title: const Text('视频馆'),
        actions: [
          IconButton(
            tooltip: '投稿视频',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ComposeVideoPage()),
            ),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: Column(
        children: [
          // 话题筛选栏
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.paddingPage),
              children: [
                _TopicChip(
                  label: '全部',
                  active: _topic == null,
                  onTap: () => setState(() => _topic = null),
                ),
                ...topics.map((t) => _TopicChip(
                      label: '#$t',
                      active: _topic == t,
                      onTap: () => setState(() => _topic = t),
                    )),
              ],
            ),
          ),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Text('这个话题还没有视频',
                        style: AppTextStyles.captionStyle(context)),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(AppSpacing.paddingPage),
                    itemCount: list.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.gapCard),
                    itemBuilder: (context, i) =>
                        _VideoCard(video: list[i]),
                  ),
          ),
        ],
      ),
    );
  }
}

class _TopicChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _TopicChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.gapSmall),
      child: ChoiceChip(
        label: Text(label),
        selected: active,
        onSelected: (_) => onTap(),
        backgroundColor: Theme.of(context).cardTheme.color,
        selectedColor: AppColors.primary,
        labelStyle: TextStyle(
          color: active
              ? Theme.of(context).colorScheme.onPrimary
              : Theme.of(context).colorScheme.onSurface,
        ),
        side: BorderSide.none,
      ),
    );
  }
}

class _VideoCard extends StatelessWidget {
  final VideoItem video;

  const _VideoCard({required this.video});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => VideoDetailPage(video: video)),
      ),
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
            // 封面（16:9）+ 播放角标 + 时长
            AspectRatio(
              aspectRatio: 16 / 9,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppImage(
                    path: video.coverAsset,
                    fit: BoxFit.cover,
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black38],
                      ),
                    ),
                  ),
                  const Center(
                    child: CircleAvatar(
                      radius: 22,
                      backgroundColor: Colors.black54,
                      child: Icon(Icons.play_arrow,
                          color: Colors.white, size: 26),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        video.duration,
                        style: const TextStyle(
                            color: Colors.white, fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.paddingCard),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    video.title,
                    style: AppTextStyles.titleCardStyle(context),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusButton),
                        ),
                        child: Text(
                          video.topicTag,
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      if (video.isUserPosted) ...[
                        const SizedBox(width: 6),
                        const Text('投稿',
                            style: TextStyle(
                                fontSize: 11, color: AppColors.accentPurple)),
                      ],
                      const Spacer(),
                      Text(
                        '${video.source} · ${video.date}',
                        style: AppTextStyles.captionStyle(context),
                      ),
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
