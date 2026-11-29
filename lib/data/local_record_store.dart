import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 心愿单周边条目
class WishlistItem {
  final String id;
  final String name; // 周边名称
  final String? coverAsset; // 图片资源
  final String? price; // 价格展示文案
  final String note; // 备注

  const WishlistItem({
    required this.id,
    required this.name,
    this.coverAsset,
    this.price,
    required this.note,
  });

  factory WishlistItem.fromJson(Map<String, dynamic> json) => WishlistItem(
        id: json['id'] as String,
        name: json['name'] as String,
        coverAsset: json['coverAsset'] as String?,
        price: json['price'] as String?,
        note: json['note'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'coverAsset': coverAsset,
        'price': price,
        'note': note,
      };
}

/// 听歌记录条目（专辑 id + 记录时间）
class ListenRecord {
  final String albumId;
  final String title;
  final String time;

  const ListenRecord({
    required this.albumId,
    required this.title,
    required this.time,
  });

  factory ListenRecord.fromJson(Map<String, dynamic> json) => ListenRecord(
        albumId: json['albumId'] as String,
        title: json['title'] as String,
        time: json['time'] as String,
      );

  Map<String, dynamic> toJson() => {
        'albumId': albumId,
        'title': title,
        'time': time,
      };
}

/// 浏览历史条目（专辑 id + 标题 + 时间）
class HistoryRecord {
  final String albumId;
  final String title;
  final String time;

  const HistoryRecord({
    required this.albumId,
    required this.title,
    required this.time,
  });

  factory HistoryRecord.fromJson(Map<String, dynamic> json) => HistoryRecord(
        albumId: json['albumId'] as String,
        title: json['title'] as String,
        time: json['time'] as String,
      );

  Map<String, dynamic> toJson() => {
        'albumId': albumId,
        'title': title,
        'time': time,
      };
}

/// 本地记录存储服务（shared_preferences）
class LocalRecordStore extends ChangeNotifier {
  static const String _kWishlist = 'wishlist_items';
  static const String _kListen = 'listen_records';
  static const String _kHistory = 'history_records';

  final List<WishlistItem> _wishlist = [];
  final List<ListenRecord> _listen = [];
  final List<HistoryRecord> _history = [];

  List<WishlistItem> get wishlist => List.unmodifiable(_wishlist);
  List<ListenRecord> get listenRecords => List.unmodifiable(_listen);
  List<HistoryRecord> get historyRecords => List.unmodifiable(_history);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      _wishlist
        ..clear()
        ..addAll(_decodeList(prefs.getString(_kWishlist)).map((e) => WishlistItem.fromJson(e)));
      _listen
        ..clear()
        ..addAll(_decodeList(prefs.getString(_kListen)).map((e) => ListenRecord.fromJson(e)));
      _history
        ..clear()
        ..addAll(_decodeList(prefs.getString(_kHistory)).map((e) => HistoryRecord.fromJson(e)));
    } catch (_) {
      // 本地数据损坏时保留空列表，保证 App 能正常启动
    }
    notifyListeners();
  }

  // —— 心愿单 ——
  Future<void> addWishlist(WishlistItem item) async {
    _wishlist.add(item);
    await _persist(_kWishlist, _wishlist.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  Future<void> removeWishlist(String id) async {
    _wishlist.removeWhere((e) => e.id == id);
    await _persist(_kWishlist, _wishlist.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  // —— 听歌记录 ——
  Future<void> addListen(ListenRecord record) async {
    _listen.insert(0, record);
    await _persist(_kListen, _listen.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  Future<void> clearListen() async {
    _listen.clear();
    await _persist(_kListen, []);
    notifyListeners();
  }

  // —— 浏览历史 ——
  Future<void> addHistory(HistoryRecord record) async {
    _history.removeWhere((e) => e.albumId == record.albumId);
    _history.insert(0, record);
    await _persist(_kHistory, _history.map((e) => e.toJson()).toList());
    notifyListeners();
  }

  Future<void> clearHistory() async {
    _history.clear();
    await _persist(_kHistory, []);
    notifyListeners();
  }

  List<Map<String, dynamic>> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = Uri.decodeComponent(raw);
      final list = jsonDecode(decoded) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  Future<void> _persist(String key, List<Map<String, dynamic>> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, Uri.encodeComponent(jsonEncode(data)));
  }
}
