import 'package:flutter/material.dart';

import '../main.dart';
import '../data/user_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 积分中心：等级、签到、积分明细
class PointsPage extends StatelessWidget {
  const PointsPage({super.key});

  static const _rules = [
    ('每日签到', '+5'),
    ('收藏专辑', '+2'),
    ('浏览专辑', '+1'),
    ('发布帖子', '+10'),
    ('发表评论', '+5'),
    ('发布资讯', '+20'),
  ];

  @override
  Widget build(BuildContext context) {
    final user = ListenableProvider.of(context).user;

    return Scaffold(
      appBar: AppBar(title: const Text('积分中心')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.paddingCard),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.primary, Color(0xFFF4A6C6)],
              ),
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${user.points}',
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        height: 1,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 4),
                      child: Text(
                        '积分',
                        style: TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Lv.${user.level} ${user.levelName}',
                        style: const TextStyle(color: Colors.white, fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: user.levelProgress,
                    minHeight: 6,
                    backgroundColor: Colors.white24,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  user.pointsToNextLevel == 0
                      ? '已达最高等级'
                      : '再获得 ${user.pointsToNextLevel} 积分升到 Lv.${user.level + 1}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapCard),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: user.canSignToday
                  ? () async {
                      final ok = await user.signIn();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(ok ? '签到成功，积分 +5' : '今天已经签过啦'),
                        ),
                      );
                    }
                  : null,
              icon: const Icon(Icons.calendar_month_outlined),
              label: Text(user.canSignToday ? '每日签到 +5' : '今天已签到'),
            ),
          ),
          const SizedBox(height: AppSpacing.gapCard),
          Container(
            padding: const EdgeInsets.all(AppSpacing.paddingCard),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: _SignCalendar(user: user),
          ),
          const SizedBox(height: AppSpacing.gapCard),
          Text('积分怎么来', style: AppTextStyles.titleCardStyle(context)),
          const SizedBox(height: AppSpacing.gapSmall),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.paddingCard,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: Column(
              children: [
                for (final r in _rules)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(r.$1, style: AppTextStyles.bodyStyle(context)),
                        ),
                        Text(
                          r.$2,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.gapCard),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('积分明细', style: AppTextStyles.titleCardStyle(context)),
              Text('最近 ${user.logs.length} 条', style: AppTextStyles.captionStyle(context)),
            ],
          ),
          const SizedBox(height: AppSpacing.gapSmall),
          if (user.logs.isEmpty)
            Container(
              padding: const EdgeInsets.all(AppSpacing.paddingCard),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              child: const Text('还没有积分记录，签到或发帖试试。'),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                boxShadow: AppSpacing.cardShadow,
              ),
              child: Column(
                children: [
                  for (final log in user.logs)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.bolt, size: 20),
                      title: Text(log.reason, style: AppTextStyles.bodyStyle(context)),
                      subtitle: Text(log.time, style: AppTextStyles.captionStyle(context)),
                      trailing: Text(
                        log.delta > 0 ? '+${log.delta}' : '${log.delta}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: log.delta > 0
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.error,
                        ),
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

/// 签到月历：当月已签日期高亮，显示连续签到天数
class _SignCalendar extends StatelessWidget {
  final UserStore user;

  const _SignCalendar({required this.user});

  String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final first = DateTime(now.year, now.month, 1);
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final lead = first.weekday - 1; // 周一开头
    final monthPrefix = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final monthSigned = user.signDates
        .where((d) => d.startsWith(monthPrefix))
        .length;

    final cells = <Widget>[];
    for (var i = 0; i < lead; i++) cells.add(const SizedBox.shrink());
    for (var day = 1; day <= daysInMonth; day++) {
      final date = DateTime(now.year, now.month, day);
      final key = _ymd(date);
      final signed = user.signedOn(key);
      final isToday = day == now.day;
      cells.add(Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: signed ? AppColors.primary : null,
          borderRadius: BorderRadius.circular(10),
          border: isToday
              ? Border.all(color: Theme.of(context).colorScheme.primary, width: 1.5)
              : null,
        ),
        child: Text(
          '$day',
          style: AppTextStyles.bodyStyle(context).copyWith(
            color: signed ? Colors.white : null,
            fontWeight: isToday ? FontWeight.w700 : FontWeight.normal,
          ),
        ),
      ));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '${now.year} 年 ${now.month} 月',
              style: AppTextStyles.titleCardStyle(context),
            ),
            const Spacer(),
            Text('连续签到 ${user.signStreak} 天',
                style: AppTextStyles.captionStyle(context)),
          ],
        ),
        const SizedBox(height: 6),
        Text('本月已签 $monthSigned 天', style: AppTextStyles.captionStyle(context)),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final w in ['一', '二', '三', '四', '五', '六', '日'])
              Text(w, style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
        const SizedBox(height: 6),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 7,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          children: cells,
        ),
      ],
    );
  }
}
