import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/news_item.dart';
import 'api_client.dart';
import 'auth_api.dart';
import 'news_data.dart';

/// 资讯仓库。
///
/// - 配置了后端：从 `/api/news` 拉取，发布 / 删除走服务端
/// - 未配置后端：内置资讯 + 本机上传，持久化到 shared_preferences
class NewsStore extends ChangeNotifier {
  static const String _kUserNews = 'user_news';

  final List<NewsItem> _userItems = [];
  final List<NewsItem> _remoteItems = [];

  bool _remote = false;
  String? _lastError;

  /// 用户上传的排在最前，其余沿用内置顺序
  List<NewsItem> get items =>
      _remote ? List.unmodifiable(_remoteItems) : [..._userItems, ...NewsData.items];

  int get userCount => _remote ? _remoteItems.where((n) => n.isUser).length : _userItems.length;

  bool get isRemote => _remote;
  String? get lastError => _lastError;

  Future<void> load() async {
    if (ApiConfig.hasBackend) {
      try {
        await refresh();
        return;
      } catch (e) {
        _lastError = e.toString();
        debugPrint('[NewsStore] 远程加载失败，回退本地：$e');
      }
    }

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kUserNews);
    _userItems.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(Uri.decodeComponent(raw)) as List<dynamic>;
        _userItems.addAll(
          decoded.map((e) => NewsItem.fromJson(e as Map<String, dynamic>)),
        );
      } catch (_) {
        // 数据损坏时忽略，保证 App 能正常启动
      }
    }
    _remote = false;
    notifyListeners();
  }

  Future<void> refresh() async {
    final data = await ApiClient.instance.get('/api/news', query: {'limit': 50});
    final list = (data is Map ? data['items'] as List? : null) ?? const [];
    _remoteItems
      ..clear()
      ..addAll(list.map((e) => NewsItem.fromJson((e as Map).cast<String, dynamic>())));
    _remote = true;
    notifyListeners();
  }

  /// 新增一条资讯
  Future<NewsItem> addNews({
    required String title,
    required String summary,
    required String content,
    required NewsCategory category,
    required String coverPath,
    required String author,
  }) async {
    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    if (ApiConfig.hasBackend) {
      final data = await ApiClient.instance.post('/api/news', {
        'title': title,
        'summary': summary.isEmpty ? content : summary,
        'content': content,
        'category': category.index,
        'coverAsset': coverPath,
        'source': author.isEmpty ? '本机用户' : author,
        'date': date,
        'isLatest': true,
      });
      final item = NewsItem.fromJson((data as Map).cast<String, dynamic>());
      _remoteItems.insert(0, item);
      _remote = true;
      notifyListeners();
      return item;
    }

    final item = NewsItem(
      id: 'user-news-${now.millisecondsSinceEpoch}',
      title: title,
      summary: summary.isEmpty ? content : summary,
      source: author.isEmpty ? '本机用户' : author,
      date: date,
      coverAsset: coverPath,
      category: category,
      isLatest: true,
      content: content,
      isUser: true,
    );
    _userItems.insert(0, item);
    await _persist();
    notifyListeners();
    return item;
  }

  /// 删除自己发布的资讯
  Future<void> removeNews(String id) async {
    if (ApiConfig.hasBackend) {
      try {
        await ApiClient.instance.delete('/api/news/$id');
        _remoteItems.removeWhere((e) => e.id == id);
        notifyListeners();
      } on ApiException catch (e) {
        _lastError = e.message;
      }
      return;
    }

    _userItems.removeWhere((e) => e.id == id);
    await _persist();
    notifyListeners();
  }

  List<NewsItem> byCategory(NewsCategory? category) {
    if (category == null) return items;
    return items.where((n) => n.category == category).toList();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kUserNews,
      Uri.encodeComponent(jsonEncode(_userItems.map((e) => e.toJson()).toList())),
    );
  }
}
