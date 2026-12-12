import 'package:flutter/material.dart';

import '../data/honors_api.dart';
import '../models/honor.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'hot_rank_page.dart';

/// 音乐榜单：博物馆周榜（服务端代理转发 + 离线快照）
class ChartPage extends StatefulWidget {
  const ChartPage({super.key});

  @override
  State<ChartPage> createState() => _ChartPageState();
}

class _ChartPageState extends State<ChartPage> {
  ChartData? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await HonorsApi.fetchChart();
    if (!mounted) return;
    setState(() {
      _data = data;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: AppBar(
        title: const Text('音乐榜单'),
        actions: [
          IconButton(
            tooltip: '站内帖子热度榜',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const HotRankPage()),
            ),
            icon: const Icon(Icons.local_fire_department_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.paddingPage,
                  AppSpacing.gapMedium,
                  AppSpacing.paddingPage,
                  32,
                ),
                children: [
                  _ChartHeader(data: data),
                  const SizedBox(height: AppSpacing.gapCard),
                  if (data == null || data.entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        '榜单暂时拉不到，下拉刷新一下。',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.captionStyle(context),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                      ),
                      child: Column(
                        children: [
                          for (var i = 0; i < data.entries.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                indent: 56,
                                color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
                              ),
                            _ChartRow(entry: data.entries[i]),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpacing.gapCard),
                  Text(
                    '口径：按加权播放量（MediaBase / 流媒体综合）统计，单位 M 为百万次；'
                    'WOC 为在榜周数，Peak 为历史最高名次。数据来自专辑博物馆周榜，每周四更新。',
                    style: AppTextStyles.captionStyle(context).copyWith(height: 1.65),
                  ),
                ],
              ),
            ),
    );
  }
}

class _ChartHeader extends StatelessWidget {
  final ChartData? data;

  const _ChartHeader({required this.data});

  @override
  Widget build(BuildContext context) {
    final d = data;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE5636E), Color(0xFFB565D8)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              const Text(
                'Taylor Swift 单曲周榜',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'WEEKLY',
                  style: TextStyle(color: Colors.white, fontSize: 10, letterSpacing: 1.2),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            d == null ? '数据加载中' : '统计周 ${d.weekStart} – ${d.weekEnd}',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            d == null
                ? '每周更新一次'
                : '共 ${d.entries.length} 首在榜 · 更新于 ${d.chartDate}',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.72), fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _ChartRow extends StatelessWidget {
  final ChartEntry entry;

  const _ChartRow({required this.entry});

  String get _changeText {
    if (entry.change == '=' || entry.change.isEmpty) return '持平';
    return entry.change.startsWith('-') ? '下降 ${entry.change.substring(1)}' : '上升 ${entry.change.replaceAll('+', '')}';
  }

  Color _changeColor(BuildContext context) {
    if (entry.change.startsWith('-')) return const Color(0xFF3E8E5A);
    if (entry.change.startsWith('+')) return AppColors.primary;
    return AppTextStyles.captionStyle(context).color ?? Colors.grey;
  }

  @override
  Widget build(BuildContext context) {
    final top3 = entry.rank <= 3;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: top3 ? const Color(0x1AE5636E) : const Color(0x0D000000),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '${entry.rank}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: top3 ? AppColors.primary : Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${entry.album} · 在榜 ${entry.woc} 周 · 峰值 #${entry.peak}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.captionStyle(context),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                entry.units,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                _changeText,
                style: TextStyle(fontSize: 11, color: _changeColor(context)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
