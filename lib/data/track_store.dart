import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 单曲收藏：以「专辑 id::曲名」为键持久化到本机。
class TrackStore extends ChangeNotifier {
  static const String _key = 'favorite_track_keys';

  final Set<String> _keys = {};

  String _keyOf(String albumId, String trackName) => '$albumId::$trackName';

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _keys
      ..clear()
      ..addAll(prefs.getStringList(_key) ?? const []);
    notifyListeners();
  }

  bool isFavorite(String albumId, String trackName) =>
      _keys.contains(_keyOf(albumId, trackName));

  int get count => _keys.length;

  Future<bool> toggle(String albumId, String trackName) async {
    final key = _keyOf(albumId, trackName);
    if (!_keys.remove(key)) _keys.add(key);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, _keys.toList());
    notifyListeners();
    return _keys.contains(key);
  }
}
