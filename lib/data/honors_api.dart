
import 'package:flutter/foundation.dart';

import '../models/honor.dart';
import 'api_client.dart';
import 'auth_api.dart';

/// 荣誉馆数据：优先取服务端 `/api/honors`、`/api/chart`、`/api/supporters`，
/// 连不上时用内置数据 + 本机日期现场算，保证离线也能看到生日和纪念日。
class HonorsApi {
  HonorsApi._();

  static Future<HonorInfo> fetchHonors() async {
    if (ApiConfig.hasBackend) {
      try {
        final res = await ApiClient.instance.get('/api/honors');
        final map = (res is Map<String, dynamic>) ? res : <String, dynamic>{};
        if ((map['albums'] as List?)?.isNotEmpty == true) {
          return HonorInfo.fromJson(map);
        }
      } catch (e) {
        debugPrint('[HonorsApi] /api/honors 失败，用本地数据：$e');
      }
    }
    return HonorLocal.build();
  }

  static Future<ChartData?> fetchChart() async {
    if (ApiConfig.hasBackend) {
      try {
        final res = await ApiClient.instance.get('/api/chart');
        final map = (res is Map<String, dynamic>) ? res : <String, dynamic>{};
        if ((map['entries'] as List?)?.isNotEmpty == true) {
          return ChartData.fromJson(map);
        }
      } catch (e) {
        debugPrint('[HonorsApi] /api/chart 失败，用离线快照：$e');
      }
    }
    return ChartData.fromJson(_chartFallback);
  }

  static Future<List<Supporter>> fetchSupporters() async {
    if (ApiConfig.hasBackend) {
      try {
        final res = await ApiClient.instance.get('/api/supporters');
        final map = (res is Map<String, dynamic>) ? res : <String, dynamic>{};
        final items = ((map['items'] as List?) ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(Supporter.fromJson)
            .toList();
        if (items.isNotEmpty) return items;
      } catch (e) {
        debugPrint('[HonorsApi] /api/supporters 失败，用本地名单：$e');
      }
    }
    return HonorLocal.supporters;
  }

  /// 2026-12-03 期周榜快照：接口不通时至少能看到一版真实数据
  static const Map<String, dynamic> _chartFallback = {
    'chart_date': '2026-12-03',
    'week_start': '2026-11-27',
    'week_end': '2026-12-03',
    'weekly_source': 'weighted',
    'entries': [
      {'rank': 1, 'title': 'The Fate of Ophelia', 'album': 'The Life of a Showgirl', 'units': '6.66M', 'woc': 61, 'change': '=', 'peak': 55},
      {'rank': 2, 'title': 'Patient Zero', 'album': 'The Life of a Showgirl', 'units': '4.75M', 'woc': 10, 'change': '=', 'peak': 4},
      {'rank': 3, 'title': 'Blank Space', 'album': '1989', 'units': '4.29M', 'woc': 241, 'change': '=', 'peak': 29},
      {'rank': 4, 'title': 'Love Story', 'album': "Fearless (Taylor's Version)", 'units': '2.64M', 'woc': 163, 'change': '+1', 'peak': 12},
      {'rank': 5, 'title': 'Shake It Off', 'album': '1989', 'units': '2.47M', 'woc': 239, 'change': '+1', 'peak': 5},
      {'rank': 6, 'title': 'Christmas Tree Farm', 'album': 'The Taylor Swift Holiday Collection', 'units': '2.46M', 'woc': 37, 'change': '+15', 'peak': 2},
      {'rank': 7, 'title': 'Style', 'album': '1989', 'units': '2.29M', 'woc': 238, 'change': '=', 'peak': 1},
      {'rank': 8, 'title': 'All Too Well', 'album': "Red (Taylor's Version)", 'units': '2.14M', 'woc': 174, 'change': '+1', 'peak': 19},
      {'rank': 9, 'title': 'You Belong With Me', 'album': "Fearless (Taylor's Version)", 'units': '2.10M', 'woc': 157, 'change': '-1', 'peak': 9},
      {'rank': 10, 'title': 'Cruel Summer', 'album': 'Lover', 'units': '2.06M', 'woc': 243, 'change': '=', 'peak': 90},
      {'rank': 11, 'title': 'I Knew It, I Knew You', 'album': 'Misc & Standalone', 'units': '2.04M', 'woc': 26, 'change': '-7', 'peak': 2},
      {'rank': 12, 'title': 'Opalite', 'album': 'The Life of a Showgirl', 'units': '2.02M', 'woc': 61, 'change': '-1', 'peak': 35},
      {'rank': 13, 'title': 'cardigan', 'album': 'folklore', 'units': '1.86M', 'woc': 244, 'change': '-1', 'peak': 10},
      {'rank': 14, 'title': 'Wildest Dreams', 'album': '1989', 'units': '1.64M', 'woc': 88, 'change': '-1', 'peak': 1},
      {'rank': 15, 'title': 'Enchanted', 'album': 'Speak Now', 'units': '1.46M', 'woc': 123, 'change': '=', 'peak': 1},
    ],
  };
}

/// 内置荣誉数据：服务端不可达时用，日期按本机时间实时算
class HonorLocal {
  HonorLocal._();

  static const List<List<dynamic>> _albums = [
    ['debut', 'Taylor Swift', '同名首专', 2006, 10, 24, 'original'],
    ['fearless', 'Fearless', '无畏', 2008, 11, 11, 'original'],
    ['speak-now', 'Speak Now', '爱的告白', 2010, 10, 25, 'original'],
    ['red', 'Red', '红', 2012, 10, 22, 'original'],
    ['1989', '1989', '1989', 2014, 10, 27, 'original'],
    ['reputation', 'reputation', '声誉', 2017, 11, 10, 'original'],
    ['lover', 'Lover', '恋人', 2019, 8, 23, 'original'],
    ['folklore', 'folklore', '民间传说', 2020, 7, 24, 'original'],
    ['evermore', 'evermore', '永恒', 2020, 12, 11, 'original'],
    ['midnights', 'Midnights', '午夜', 2022, 10, 21, 'original'],
    ['ttpd', 'The Tortured Poets Department', '苦难诗人部', 2024, 4, 19, 'original'],
    ['showgirl', 'The Life of a Showgirl', '歌舞女郎的一生', 2025, 10, 3, 'original'],
    ['fearless-tv', "Fearless (Taylor's Version)", '无畏（重录版）', 2021, 4, 9, 'taylorVersion'],
    ['red-tv', "Red (Taylor's Version)", '红（重录版）', 2021, 11, 12, 'taylorVersion'],
    ['speak-now-tv', "Speak Now (Taylor's Version)", '爱的告白（重录版）', 2023, 7, 7, 'taylorVersion'],
    ['1989-tv', "1989 (Taylor's Version)", '1989（重录版）', 2023, 10, 27, 'taylorVersion'],
  ];

  static const List<HonorAchievement> achievements = [
    HonorAchievement(key: 'grammy', label: '格莱美', value: '14 座', note: '63 次提名；年度专辑 4 次，史上唯一四封'),
    HonorAchievement(key: 'aoty', label: '年度专辑', value: '4 座', note: 'Fearless / 1989 / folklore / Midnights'),
    HonorAchievement(key: 'ama', label: '全美音乐奖', value: '40 座', note: '史上获奖最多的艺人'),
    HonorAchievement(key: 'bbma', label: '公告牌音乐奖', value: '49 座', note: '史上获奖最多的艺人'),
    HonorAchievement(key: 'vma', label: 'MTV 录影带大奖', value: '30 座', note: '年度录影带 5 次，史上最多'),
    HonorAchievement(key: 'ifpi', label: 'IFPI 全球唱片艺人', value: '5 次', note: '年度全球唱片艺人获奖次数最多'),
    HonorAchievement(key: 'eras', label: 'The Eras Tour', value: '149 场', note: '跨 5 大洲，票房约 20.8 亿美元，史上最高'),
    HonorAchievement(key: '20y', label: '出道二十周年', value: '2006 – 2026', note: '从 Tim McGraw 到 The Life of a Showgirl'),
  ];

  static const List<Supporter> supporters = [
    Supporter(id: 'taylorx', name: 'TaylorX', role: '官方代购 · 拼团支持', note: '正版专辑拼团直邮，团长独立经营，长期补贴拼团运费', tier: 'gold'),
    Supporter(id: 'all-swifties', name: '全体 Swifties', role: '内容 · 内测 · 反馈', note: '投稿、纠错、陪着这个站一点点长大的人', tier: 'gold'),
  ];

  static DateTime today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  static int _dayNumber(DateTime d) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000;

  static int daysUntil(DateTime today, int month, int day) {
    final todayN = _dayNumber(today);
    var n = _dayNumber(DateTime(today.year, month, day));
    if (n < todayN) n = _dayNumber(DateTime(today.year + 1, month, day));
    return n - todayN;
  }

  static HonorInfo build() {
    final t = today();
    final list = <HonorAlbumDate>[];
    final todayItems = <HonorAlbumDate>[];
    for (final row in _albums) {
      final date = DateTime(row[3] as int, row[4] as int, row[5] as int);
      final d = daysUntil(t, date.month, date.day);
      final item = HonorAlbumDate(
        id: row[0] as String,
        title: row[1] as String,
        zh: row[2] as String,
        date: date,
        kind: row[6] as String,
        daysUntil: d,
      );
      list.add(item);
      if (d == 0) todayItems.add(item);
    }
    final upcoming = list.where((e) => e.daysUntil > 0).toList()
      ..sort((a, b) => a.daysUntil.compareTo(b.daysUntil));

    final birthdayDays = daysUntil(t, 12, 13);
    final birthdayYear = t.year + ((t.month == 12 && t.day > 13) ? 1 : 0);
    final debut = HonorDebut(
      date: DateTime(2006, 6, 19),
      daysUntil: daysUntil(t, 6, 19),
      yearsSince: t.year - 2006,
    );

    return HonorInfo(
      today: t,
      todayItems: todayItems,
      birthday: HonorBirthday(
        date: DateTime(1989, 12, 13),
        daysUntil: birthdayDays,
        turningAge: birthdayYear - 1989,
        isToday: birthdayDays == 0,
      ),
      debut: debut,
      upcoming: upcoming.take(6).toList(),
      albums: list,
      achievements: achievements,
    );
  }
}
