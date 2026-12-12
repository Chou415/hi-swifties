/// 荣誉纪念日 / 榜单 / 鸣谢 的数据模型
library;

DateTime _parseDate(String raw) {
  final parts = raw.split('-');
  if (parts.length < 3) return DateTime(2000);
  return DateTime(
    int.tryParse(parts[0]) ?? 2000,
    int.tryParse(parts[1]) ?? 1,
    int.tryParse(parts[2]) ?? 1,
  );
}

/// 专辑发行纪念日
class HonorAlbumDate {
  final String id;
  final String title;
  final String zh;
  final DateTime date;
  final String kind; // original / taylorVersion / debut / birthday
  final int daysUntil;

  const HonorAlbumDate({
    required this.id,
    required this.title,
    required this.zh,
    required this.date,
    required this.kind,
    required this.daysUntil,
  });

  factory HonorAlbumDate.fromJson(Map<String, dynamic> json) {
    return HonorAlbumDate(
      id: '${json['id'] ?? ''}',
      title: '${json['title'] ?? ''}',
      zh: '${json['zh'] ?? ''}',
      date: _parseDate('${json['date'] ?? ''}'),
      kind: '${json['kind'] ?? 'original'}',
      daysUntil: (json['daysUntil'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isTaylorVersion => kind == 'taylorVersion';
}

class HonorBirthday {
  final DateTime date;
  final int daysUntil;
  final int turningAge;
  final bool isToday;

  const HonorBirthday({
    required this.date,
    required this.daysUntil,
    required this.turningAge,
    required this.isToday,
  });

  factory HonorBirthday.fromJson(Map<String, dynamic> json) {
    return HonorBirthday(
      date: _parseDate('${json['date'] ?? '1989-12-13'}'),
      daysUntil: (json['daysUntil'] as num?)?.toInt() ?? 0,
      turningAge: (json['turningAge'] as num?)?.toInt() ?? 0,
      isToday: json['isToday'] == true,
    );
  }
}

class HonorDebut {
  final DateTime date;
  final int daysUntil;
  final int yearsSince;

  const HonorDebut({
    required this.date,
    required this.daysUntil,
    required this.yearsSince,
  });

  factory HonorDebut.fromJson(Map<String, dynamic> json) {
    return HonorDebut(
      date: _parseDate('${json['date'] ?? '2006-06-19'}'),
      daysUntil: (json['daysUntil'] as num?)?.toInt() ?? 0,
      yearsSince: (json['yearsSince'] as num?)?.toInt() ?? 0,
    );
  }
}

class HonorAchievement {
  final String key;
  final String label;
  final String value;
  final String note;

  const HonorAchievement({
    required this.key,
    required this.label,
    required this.value,
    required this.note,
  });

  factory HonorAchievement.fromJson(Map<String, dynamic> json) {
    return HonorAchievement(
      key: '${json['key'] ?? ''}',
      label: '${json['label'] ?? ''}',
      value: '${json['value'] ?? ''}',
      note: '${json['note'] ?? ''}',
    );
  }
}

/// 荣誉馆总数据
class HonorInfo {
  final DateTime today;
  final List<HonorAlbumDate> todayItems;
  final HonorBirthday birthday;
  final HonorDebut debut;
  final List<HonorAlbumDate> upcoming;
  final List<HonorAlbumDate> albums;
  final List<HonorAchievement> achievements;

  const HonorInfo({
    required this.today,
    required this.todayItems,
    required this.birthday,
    required this.debut,
    required this.upcoming,
    required this.albums,
    required this.achievements,
  });

  factory HonorInfo.fromJson(Map<String, dynamic> json) {
    final t = json['today'] as Map<String, dynamic>? ?? const {};
    return HonorInfo(
      today: _parseDate('${t['date'] ?? ''}'),
      todayItems: ((t['items'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HonorAlbumDate.fromJson)
          .toList(),
      birthday: HonorBirthday.fromJson(
          (json['birthday'] as Map<String, dynamic>?) ?? const {}),
      debut: HonorDebut.fromJson(
          (json['debut'] as Map<String, dynamic>?) ?? const {}),
      upcoming: ((json['upcoming'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HonorAlbumDate.fromJson)
          .toList(),
      albums: ((json['albums'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HonorAlbumDate.fromJson)
          .toList(),
      achievements: ((json['achievements'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(HonorAchievement.fromJson)
          .toList(),
    );
  }
}

class Supporter {
  final String id;
  final String name;
  final String role;
  final String note;
  final String tier;

  const Supporter({
    required this.id,
    required this.name,
    required this.role,
    required this.note,
    required this.tier,
  });

  factory Supporter.fromJson(Map<String, dynamic> json) {
    return Supporter(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? ''}',
      role: '${json['role'] ?? ''}',
      note: '${json['note'] ?? ''}',
      tier: '${json['tier'] ?? 'normal'}',
    );
  }
}

class ChartEntry {
  final int rank;
  final String title;
  final String album;
  final String units;
  final int woc;
  final String change;
  final int peak;

  const ChartEntry({
    required this.rank,
    required this.title,
    required this.album,
    required this.units,
    required this.woc,
    required this.change,
    required this.peak,
  });

  factory ChartEntry.fromJson(Map<String, dynamic> json) {
    return ChartEntry(
      rank: (json['rank'] as num?)?.toInt() ?? 0,
      title: '${json['title'] ?? ''}',
      album: '${json['album'] ?? ''}',
      units: '${json['units'] ?? ''}',
      woc: (json['woc'] as num?)?.toInt() ?? 0,
      change: '${json['change'] ?? '='}',
      peak: (json['peak'] as num?)?.toInt() ?? 0,
    );
  }
}

class ChartData {
  final String chartDate;
  final String weekStart;
  final String weekEnd;
  final String source;
  final List<ChartEntry> entries;

  const ChartData({
    required this.chartDate,
    required this.weekStart,
    required this.weekEnd,
    required this.source,
    required this.entries,
  });

  factory ChartData.fromJson(Map<String, dynamic> json) {
    return ChartData(
      chartDate: '${json['chart_date'] ?? ''}',
      weekStart: '${json['week_start'] ?? ''}',
      weekEnd: '${json['week_end'] ?? ''}',
      source: '${json['weekly_source'] ?? ''}',
      entries: ((json['entries'] as List?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChartEntry.fromJson)
          .toList(),
    );
  }
}
