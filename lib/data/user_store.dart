import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 积分明细条目
class PointLog {
  final String reason;
  final int delta;
  final String time;

  const PointLog({
    required this.reason,
    required this.delta,
    required this.time,
  });

  factory PointLog.fromJson(Map<String, dynamic> json) => PointLog(
        reason: json['reason'] as String? ?? '',
        delta: json['delta'] as int? ?? 0,
        time: json['time'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'reason': reason,
        'delta': delta,
        'time': time,
      };
}

/// 个人中心数据：可编辑资料 + 积分 + 签到记录 + 浏览流量，全部保存在本机
class UserStore extends ChangeNotifier {
  static const _kNickname = 'user_nickname';
  static const _kBio = 'user_bio';
  static const _kAvatar = 'user_avatar';
  static const _kCover = 'user_cover';
  static const _kPoints = 'user_points';
  static const _kLogs = 'user_point_logs';
  static const _kSignDate = 'user_sign_date';
  static const _kSignDates = 'user_sign_dates';
  static const _kDailyViews = 'user_daily_views';
  static const _kTotalViews = 'user_total_views';

  String nickname = '';
  String bio = '';
  String avatarPath = '';
  /// 个人主页封面（http 或不填）
  String coverPath = '';
  int points = 0;
  String lastSignDate = '';
  int totalViews = 0;
  final Map<String, int> dailyViews = {};
  final List<PointLog> logs = [];
  final List<String> signDates = [];

  /// 数据落盘后回调（用于账号云同步）
  VoidCallback? onChanged;

  Map<String, dynamic> cloudSnapshot() => {
        'points': points,
        'totalViews': totalViews,
        'signDates': signDates,
        'lastSignDate': lastSignDate,
        'logs': logs.map((e) => e.toJson()).toList(),
      };

  /// 用云端数据补齐本机（取更大值 / 并集，不覆盖已有的更多数据）
  Future<void> applyCloud(Map<String, dynamic> data) async {
    final remotePoints = (data['points'] as num?)?.toInt() ?? 0;
    final remoteViews = (data['totalViews'] as num?)?.toInt() ?? 0;
    final remoteSigns = (data['signDates'] as List?)?.map((e) => e.toString()).toList() ?? const <String>[];
    final remoteLast = data['lastSignDate']?.toString() ?? '';
    final remoteLogs = (data['logs'] as List?)
            ?.whereType<Map>()
            .map((e) => PointLog.fromJson(Map<String, dynamic>.from(e)))
            .toList() ??
        const <PointLog>[];
    var dirty = false;
    if (remotePoints > points) {
      points = remotePoints;
      dirty = true;
    }
    if (remoteViews > totalViews) {
      totalViews = remoteViews;
      dirty = true;
    }
    for (final d in remoteSigns) {
      if (!signDates.contains(d)) {
        signDates.add(d);
        dirty = true;
      }
    }
    if (remoteLast.compareTo(lastSignDate) > 0) {
      lastSignDate = remoteLast;
      dirty = true;
    }
    final keys = logs.map((e) => '${e.time}|${e.reason}|${e.delta}').toSet();
    for (final l in remoteLogs) {
      final k = '${l.time}|${l.reason}|${l.delta}';
      if (!keys.contains(k)) {
        logs.add(l);
        keys.add(k);
        dirty = true;
      }
    }
    logs.sort((a, b) => b.time.compareTo(a.time));
    if (logs.length > 60) logs.removeRange(60, logs.length);
    if (!dirty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kPoints, points);
    await prefs.setInt(_kTotalViews, totalViews);
    await prefs.setString(_kSignDate, lastSignDate);
    await prefs.setStringList(_kSignDates, signDates);
    await prefs.setString(_kLogs, Uri.encodeComponent(jsonEncode(logs.map((e) => e.toJson()).toList())));
    notifyListeners();
  }

  /// 等级：按积分区间划分
  String get levelName {
    if (points >= 1000) return '传奇 Swiftie';
    if (points >= 600) return '资深 Swiftie';
    if (points >= 300) return '铁粉 Swiftie';
    if (points >= 100) return '准铁粉';
    return '新手 Swiftie';
  }

  int get level {
    if (points >= 1000) return 5;
    if (points >= 600) return 4;
    if (points >= 300) return 3;
    if (points >= 100) return 2;
    return 1;
  }

  /// 距离下一等级还需要的积分；已满级返回 0
  int get pointsToNextLevel {
    if (points >= 1000) return 0;
    if (points >= 600) return 1000 - points;
    if (points >= 300) return 600 - points;
    if (points >= 100) return 300 - points;
    return 100 - points;
  }

  /// 当前等级进度（0~1）
  double get levelProgress {
    if (points >= 1000) return 1;
    final ranges = {
      1: [0, 100],
      2: [100, 300],
      3: [300, 600],
      4: [600, 1000],
    };
    final r = ranges[level]!;
    return ((points - r[0]) / (r[1] - r[0])).clamp(0.0, 1.0);
  }

  String _dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String get _today => _dateKey(DateTime.now());

  bool get canSignToday => lastSignDate != _today;

  /// 连续签到天数：今天没签从昨天起算
  int get signStreak {
    if (signDates.isEmpty) return 0;
    final set = signDates.toSet();
    final now = DateTime.now();
    var d = DateTime(now.year, now.month, now.day);
    if (!set.contains(_dateKey(d))) d = d.subtract(const Duration(days: 1));
    var streak = 0;
    while (set.contains(_dateKey(d))) {
      streak++;
      d = d.subtract(const Duration(days: 1));
    }
    return streak;
  }

  bool signedOn(String dateKey) => signDates.contains(dateKey);

  int get todayViews => dailyViews[_today] ?? 0;

  /// 最近 7 天浏览数据，按时间正序
  List<MapEntry<String, int>> get weekViews {
    final now = DateTime.now();
    final result = <MapEntry<String, int>>[];
    for (var i = 6; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      final key = _dateKey(d);
      result.add(MapEntry('${d.month}/${d.day}', dailyViews[key] ?? 0));
    }
    return result;
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    nickname = prefs.getString(_kNickname) ?? '';
    bio = prefs.getString(_kBio) ?? '';
    avatarPath = prefs.getString(_kAvatar) ?? '';
    coverPath = prefs.getString(_kCover) ?? '';
    points = prefs.getInt(_kPoints) ?? 0;
    lastSignDate = prefs.getString(_kSignDate) ?? '';
    totalViews = prefs.getInt(_kTotalViews) ?? 0;
    signDates
      ..clear()
      ..addAll(prefs.getStringList(_kSignDates) ?? const []);
    dailyViews.clear();
    logs.clear();
    final rawLogs = prefs.getString(_kLogs);
    if (rawLogs != null && rawLogs.isNotEmpty) {
      try {
        final list = jsonDecode(Uri.decodeComponent(rawLogs)) as List<dynamic>;
        logs.addAll(list.map((e) => PointLog.fromJson(e as Map<String, dynamic>)));
      } catch (_) {}
    }
    final rawViews = prefs.getString(_kDailyViews);
    if (rawViews != null && rawViews.isNotEmpty) {
      try {
        final map = jsonDecode(rawViews) as Map<String, dynamic>;
        map.forEach((k, v) => dailyViews[k] = (v as num).toInt());
      } catch (_) {}
    }
    notifyListeners();
  }

  /// 保存个人资料
  Future<void> saveProfile({
    required String nickname,
    required String bio,
    required String avatarPath,
    String? coverPath,
  }) async {
    this.nickname = nickname.trim();
    this.bio = bio.trim();
    this.avatarPath = avatarPath;
    if (coverPath != null) this.coverPath = coverPath;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kNickname, this.nickname);
    await prefs.setString(_kBio, this.bio);
    await prefs.setString(_kAvatar, this.avatarPath);
    await prefs.setString(_kCover, this.coverPath);
    notifyListeners();
  }

  /// 用服务端资料补齐本机空白字段（不覆盖用户已填内容）。
  Future<void> adoptRemoteProfile({
    String? nickname,
    String? bio,
    String? avatar,
    String? cover,
  }) async {
    var changed = false;
    if (this.nickname.isEmpty && (nickname ?? '').trim().isNotEmpty) {
      this.nickname = nickname!.trim();
      changed = true;
    }
    if (this.bio.isEmpty && (bio ?? '').trim().isNotEmpty) {
      this.bio = bio!.trim();
      changed = true;
    }
    final remoteCover = (cover ?? '').trim();
    if (remoteCover.startsWith('http') && coverPath.isEmpty) {
      coverPath = remoteCover;
      changed = true;
    }
    final remoteAvatar = (avatar ?? '').trim();
    // 服务端只认 http 头像；本机这份如果是旧的文件路径（重装/清缓存后就失效了），
    // 必须被线上地址覆盖，否则个人主页会一直空白。
    final localAvatarIsDead = avatarPath.isEmpty ||
        (!avatarPath.startsWith('http') && !avatarPath.startsWith('assets/'));
    if (remoteAvatar.startsWith('http') && localAvatarIsDead) {
      avatarPath = remoteAvatar;
      changed = true;
    } else if (avatarPath.isEmpty && remoteAvatar.isNotEmpty) {
      avatarPath = remoteAvatar;
      changed = true;
    }
    if (!changed) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kNickname, this.nickname);
    await prefs.setString(_kBio, this.bio);
    await prefs.setString(_kAvatar, avatarPath);
    notifyListeners();
  }

  /// 每日签到，一天只能签一次
  Future<bool> signIn() async {
    if (!canSignToday) return false;
    lastSignDate = _today;
    if (!signDates.contains(_today)) signDates.add(_today);
    await addPoints(5, '每日签到');
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSignDate, lastSignDate);
    await prefs.setStringList(_kSignDates, signDates);
    onChanged?.call();
    return true;
  }

  /// 增加/扣减积分并记录明细
  Future<void> addPoints(int delta, String reason) async {
    if (delta == 0) return;
    points = (points + delta).clamp(0, 1 << 30);
    final now = DateTime.now();
    logs.insert(
      0,
      PointLog(
        reason: reason,
        delta: delta,
        time:
            '${now.month}/${now.day} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
      ),
    );
    if (logs.length > 60) logs.removeRange(60, logs.length);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kPoints, points);
    await prefs.setString(
      _kLogs,
      Uri.encodeComponent(jsonEncode(logs.map((e) => e.toJson()).toList())),
    );
    notifyListeners();
    onChanged?.call();
  }

  /// 记录一次专辑浏览（用于流量面板）
  Future<void> recordView() async {
    final today = _today;
    dailyViews[today] = (dailyViews[today] ?? 0) + 1;
    totalViews += 1;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kTotalViews, totalViews);
    await prefs.setString(_kDailyViews, jsonEncode(dailyViews));
    notifyListeners();
  }
}
