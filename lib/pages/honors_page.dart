import 'package:flutter/material.dart';

import '../data/honors_api.dart';
import '../models/honor.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'chart_page.dart';

/// Taylor 荣誉馆：生日、专辑纪念日、荣誉墙、榜单预览、鸣谢
class HonorsPage extends StatefulWidget {
  const HonorsPage({super.key});

  @override
  State<HonorsPage> createState() => _HonorsPageState();
}

class _HonorsPageState extends State<HonorsPage> {
  HonorInfo? _info;
  ChartData? _chart;
  List<Supporter> _supporters = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      HonorsApi.fetchHonors(),
      HonorsApi.fetchChart(),
      HonorsApi.fetchSupporters(),
    ]);
    if (!mounted) return;
    setState(() {
      _info = results[0] as HonorInfo;
      _chart = results[1] as ChartData?;
      _supporters = results[2] as List<Supporter>;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return Scaffold(
      appBar: AppBar(title: const Text('Taylor 荣誉馆')),
      body: _loading || info == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.paddingPage,
                  AppSpacing.gapMedium,
                  AppSpacing.paddingPage,
                  32,
                ),
                children: [
                  _BirthdayHero(info: info),
                  const SizedBox(height: AppSpacing.gapCard),
                  _TodayCard(info: info),
                  const SizedBox(height: AppSpacing.gapCard),
                  _SectionTitle(
                    title: '最近的纪念日',
                    trailing: '按今天往后排',
                  ),
                  const SizedBox(height: AppSpacing.gapSmall),
                  _AnniversaryList(info: info),
                  const SizedBox(height: AppSpacing.gapCard),
                  const _SectionTitle(
                    title: '荣誉墙',
                    trailing: '截至 2026 · 12',
                  ),
                  const SizedBox(height: AppSpacing.gapSmall),
                  _AchievementsGrid(items: info.achievements),
                  const SizedBox(height: AppSpacing.gapCard),
                  _ChartPreview(
                    chart: _chart,
                    onOpen: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ChartPage()),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.gapCard),
                  _SupportersSection(items: _supporters),
                  const SizedBox(height: 18),
                  Text(
                    '纪念日按北京时间计算。奖项数据来自格莱美官网、全美音乐奖与公告牌公开统计；'
                    '榜单由专辑博物馆周榜提供，每周更新一次。',
                    style: AppTextStyles.captionStyle(context),
                  ),
                  ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String? trailing;

  const _SectionTitle({required this.title, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, right: 2, top: 2),
      child: Row(
        children: [
          Text(title, style: AppTextStyles.titleCardStyle(context)),
          const Spacer(),
          if (trailing != null)
            Text(trailing!, style: AppTextStyles.captionStyle(context)),
        ],
      ),
    );
  }
}

/// 生日主视觉：1989.12.13，倒计时或当天祝福
class _BirthdayHero extends StatelessWidget {
  final HonorInfo info;

  const _BirthdayHero({required this.info});

  String get _main {
    final b = info.birthday;
    if (b.isToday) return 'Taylor ${b.turningAge} 岁生日快乐';
    if (b.daysUntil == 1) return '明天是 Taylor 的 ${b.turningAge} 岁生日';
    return '距 Taylor ${b.turningAge} 岁生日还有 ${b.daysUntil} 天';
  }

  @override
  Widget build(BuildContext context) {
    final b = info.birthday;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFE5636E), Color(0xFFF08A5D), Color(0xFFB565D8)],
          stops: [0.0, 0.55, 1.0],
        ),
        boxShadow: const [
          BoxShadow(color: Color(0x33E5636E), blurRadius: 20, offset: Offset(0, 10)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text(
                  'HONOR · 荣誉纪念日',
                  style: TextStyle(color: Colors.white, fontSize: 11, letterSpacing: 1.2),
                ),
              ),
              const Spacer(),
              const Icon(Icons.cake_outlined, color: Colors.white70, size: 18),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            _main,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 24,
              height: 1.3,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '1989 年 12 月 13 日 · 宾夕法尼亚州雷丁',
            style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: 12.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _HeroStat(
                value: '${DateTime.now().year - 2006}',
                label: '出道年数',
              ),
              const SizedBox(width: 10),
              _HeroStat(
                value: '${b.isToday ? b.turningAge : b.turningAge - 1} → ${b.turningAge}',
                label: '即将到来的岁数',
              ),
              const SizedBox(width: 10),
              _HeroStat(
                value: b.isToday ? '今天' : '${b.daysUntil} 天',
                label: '生日倒计时',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String value;
  final String label;

  const _HeroStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8),
                fontSize: 10.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 今天是什么纪念日；没有就提示下一个
class _TodayCard extends StatelessWidget {
  final HonorInfo info;

  const _TodayCard({required this.info});

  @override
  Widget build(BuildContext context) {
    final card = AppColors.card(context);
    final today = info.todayItems;
    final has = today.isNotEmpty;

    String head;
    String body;
    if (has) {
      final item = today.first;
      final years = info.today.year - item.date.year;
      if (item.kind == 'birthday') {
        head = '今天 · Taylor ${info.birthday.turningAge} 岁生日';
        body = '1989 年的今天，故事开始';
      } else if (item.kind == 'debut') {
        head = '今天 · 出道 $years 周年';
        body = '2006 年的今天，Tim McGraw 发行';
      } else {
        head = '今天 ·《${item.title}》${years > 0 ? '发行 $years 周年' : '发行日'}';
        body = item.zh.isEmpty ? '把这一天记在荣誉馆里' : '${item.zh} · ${item.date.year} 年 ${item.date.month} 月 ${item.date.day} 日';
      }
    } else if (info.birthday.isToday) {
      head = '今天 · Taylor 生日';
      body = '1989 年的今天，故事开始';
    } else {
      final next = info.upcoming.isEmpty ? null : info.upcoming.first;
      head = next == null
          ? '今天没有纪念日'
          : '今天没有纪念日，下一个是《${next.title}》';
      body = next == null
          ? '翻翻下面的荣誉墙'
          : '${next.daysUntil} 天后 · 第 ${_nextYears(next)} 周年';
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        border: Border.all(color: const Color(0x33D4A373)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0x1AD4A373),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              has ? Icons.auto_awesome : Icons.event_note_outlined,
              color: AppColors.gold,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  head,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(body, style: AppTextStyles.captionStyle(context)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int _nextYears(HonorAlbumDate a) {
    final n = info.today.add(Duration(days: a.daysUntil));
    return n.year - a.date.year;
  }
}

/// 纪念日列表：生日 / 出道 / 专辑
class _AnniversaryList extends StatelessWidget {
  final HonorInfo info;

  const _AnniversaryList({required this.info});

  @override
  Widget build(BuildContext context) {
    final card = AppColors.card(context);
    final items = <_Row>[];
    items.add(_Row(
      title: 'Taylor 生日',
      sub: '1989 年 12 月 13 日',
      date: DateTime(2000, 12, 13),
      daysUntil: info.birthday.daysUntil,
      highlight: true,
    ));
    items.add(_Row(
      title: '出道日',
      sub: '2006 年 6 月 19 日 · Tim McGraw 发行',
      date: DateTime(2000, 6, 19),
      daysUntil: info.debut.daysUntil,
    ));
    for (final a in info.upcoming.take(6)) {
      items.add(_Row(
        title: a.title,
        sub: '${a.date.year} 年 ${a.date.month} 月 ${a.date.day} 日'
            '${a.isTaylorVersion ? ' · 重录版' : ''}',
        date: DateTime(2000, a.date.month, a.date.day),
        daysUntil: a.daysUntil,
        years: _yearsOf(a),
      ));
    }
    items.sort((a, b) => a.daysUntil.compareTo(b.daysUntil));

    return Container(
      decoration: BoxDecoration(
        color: card,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 62,
                color: Theme.of(context).dividerColor.withValues(alpha: 0.4),
              ),
            _AnniversaryRow(item: items[i]),
          ],
        ],
      ),
    );
  }

  int _yearsOf(HonorAlbumDate a) {
    final n = info.today.add(Duration(days: a.daysUntil));
    return n.year - a.date.year;
  }
}

class _Row {
  final String title;
  final String sub;
  final DateTime date;
  final int daysUntil;
  final bool highlight;
  final int? years;

  _Row({
    required this.title,
    required this.sub,
    required this.date,
    required this.daysUntil,
    this.highlight = false,
    this.years,
  });
}

class _AnniversaryRow extends StatelessWidget {
  final _Row item;

  const _AnniversaryRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final d = item.date;
    final md = '${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
    final days = item.daysUntil;
    final label = days == 0 ? '今天' : (days == 1 ? '明天' : '$days 天后');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: item.highlight ? const Color(0x1AE5636E) : const Color(0x14B565D8),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              children: [
                Text(
                  md.split('.').first,
                  style: TextStyle(
                    fontSize: 10,
                    color: item.highlight ? AppColors.primary : AppColors.accentPurple,
                  ),
                ),
                Text(
                  md.split('.').last,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: item.highlight ? AppColors.primary : AppColors.accentPurple,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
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
                  item.years != null && item.years! > 0
                      ? '${item.sub} · 第 ${item.years} 周年'
                      : item.sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.captionStyle(context),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: days <= 7 ? const Color(0x1AE5636E) : const Color(0x0F000000),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                color: days <= 7
                    ? AppColors.primary
                    : AppTextStyles.captionStyle(context).color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AchievementsGrid extends StatelessWidget {
  final List<HonorAchievement> items;

  const _AchievementsGrid({required this.items});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final cardW = (width - AppSpacing.paddingPage * 2 - 10) / 2;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final a in items)
          Container(
            width: cardW,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x26D4A373)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFFB07C46),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  a.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  a.note,
                  style: AppTextStyles.captionStyle(context).copyWith(height: 1.45, fontSize: 11.5),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ChartPreview extends StatelessWidget {
  final ChartData? chart;
  final VoidCallback onOpen;

  const _ChartPreview({required this.chart, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final entries = chart?.entries.take(3).toList() ?? const <ChartEntry>[];
    return Container(
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bar_chart_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 6),
              Text('音乐榜单', style: AppTextStyles.titleCardStyle(context)),
              const Spacer(),
              if (chart != null)
                Text(
                  '${chart!.weekStart.substring(5)} – ${chart!.weekEnd.substring(5)}',
                  style: AppTextStyles.captionStyle(context),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            Text('榜单还没加载出来', style: AppTextStyles.captionStyle(context))
          else
            for (final e in entries) ...[
              _MiniChartRow(entry: e),
              const SizedBox(height: 8),
            ],
          const SizedBox(height: 2),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onOpen,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primarySoft),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              child: const Text('查看完整周榜'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniChartRow extends StatelessWidget {
  final ChartEntry entry;

  const _MiniChartRow({required this.entry});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        SizedBox(
          width: 22,
          child: Text(
            '${entry.rank}',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: entry.rank <= 3 ? AppColors.primary : AppTextStyles.captionStyle(context).color,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            entry.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
        Text(entry.units, style: AppTextStyles.captionStyle(context)),
      ],
    );
  }
}

class _SupportersSection extends StatelessWidget {
  final List<Supporter> items;

  const _SupportersSection({required this.items});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionTitle(title: '鸣谢与支持', trailing: '一起把服务器养着'),
        const SizedBox(height: AppSpacing.gapSmall),
        Container(
          padding: const EdgeInsets.all(AppSpacing.paddingCard),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          ),
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFF3D3A2), Color(0xFFD4A373)],
                        ),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        items[i].name.substring(0, 1),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  items[i].name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: Theme.of(context).colorScheme.onSurface,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (items[i].tier == 'gold')
                                const Icon(Icons.workspace_premium, size: 15, color: Color(0xFFD4A373)),
                            ],
                          ),
                          if (items[i].role.isNotEmpty)
                            Text(
                              items[i].role,
                              style: AppTextStyles.captionStyle(context).copyWith(
                                color: AppColors.primary.withValues(alpha: 0.85),
                              ),
                            ),
                          if (items[i].note.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(items[i].note, style: AppTextStyles.captionStyle(context)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              Divider(height: 1, color: Theme.of(context).dividerColor.withValues(alpha: 0.4)),
              const SizedBox(height: 12),
              Text(
                '服务器、域名和带宽由站长老周自费维护，会员与代购团购是目前的两个补给口。'
                '名单可以随时加人——想感谢谁，直接在群里说。',
                style: AppTextStyles.captionStyle(context).copyWith(height: 1.6),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
