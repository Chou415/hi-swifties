import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/album.dart';
import 'album_data.dart';

/// 收藏状态管理（ChangeNotifier）
/// 收藏专辑 id 集合持久化到 shared_preferences，重启 App 后保留。
class FavoriteStore extends ChangeNotifier {
  static const String _key = 'favorite_album_ids';

  final Set<String> _favoriteIds = <String>{};
  bool _loaded = false;

  bool get isLoaded => _loaded;

  /// 收藏变化后回调（用于账号云同步）
  VoidCallback? onChanged;

  List<String> get ids => _favoriteIds.toList();

  /// 用云端收藏补齐本机（并集）
  Future<void> applyCloud(List<String> remoteIds) async {
    var dirty = false;
    for (final id in remoteIds) {
      if (AlbumData.byId(id) != null && _favoriteIds.add(id)) dirty = true;
    }
    if (!dirty) return;
    await _persist();
    notifyListeners();
  }

  /// 启动时从本地读取收藏 id
  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _favoriteIds
          ..clear()
          ..addAll(decoded.map((e) => e.toString()));
      } catch (_) {
        // 本地数据损坏时忽略，保证 App 能正常启动
      }
    }
    _loaded = true;
    notifyListeners();
  }

  /// 是否已收藏
  bool isFavorite(String albumId) => _favoriteIds.contains(albumId);

  /// 切换收藏，并写回本地
  Future<void> toggle(String albumId) async {
    if (_favoriteIds.contains(albumId)) {
      _favoriteIds.remove(albumId);
    } else {
      _favoriteIds.add(albumId);
    }
    await _persist();
    notifyListeners();
    onChanged?.call();
  }

  /// 收藏的专辑列表
  List<Album> get favorites => _favoriteIds
      .map((id) => AlbumData.byId(id))
      .whereType<Album>()
      .toList();

  /// 清空收藏并清除本地记录
  Future<void> clear() async {
    _favoriteIds.clear();
    await _persist();
    notifyListeners();
    onChanged?.call();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(_favoriteIds.toList()));
  }
}
