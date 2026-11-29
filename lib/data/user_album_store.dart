import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/album.dart';

/// 用户投稿的专辑数据（本机保存，展示在首页专辑板块）
class UserAlbum {
  final String id;
  final String title;
  final String titleZh;
  final int year;
  final AlbumType type;
  final String coverPath;
  final String intro;
  final List<String> tracks;
  final String author;
  final String time;

  const UserAlbum({
    required this.id,
    required this.title,
    this.titleZh = '',
    required this.year,
    required this.type,
    this.coverPath = '',
    this.intro = '',
    this.tracks = const [],
    this.author = '',
    this.time = '',
  });

  Album toAlbum() => Album(
        id: id,
        title: title,
        titleZh: titleZh.isEmpty ? null : titleZh,
        year: year,
        coverAsset: coverPath,
        type: type,
        tracks: [
          for (var i = 0; i < tracks.length; i++)
            Track(order: i + 1, name: tracks[i], duration: '—'),
        ],
        genre: author.isEmpty ? '用户投稿' : '用户投稿 · $author',
        background: intro.isEmpty ? null : intro,
      );

  factory UserAlbum.fromJson(Map<String, dynamic> json) => UserAlbum(
        id: json['id'] as String,
        title: json['title'] as String,
        titleZh: json['titleZh'] as String? ?? '',
        year: json['year'] as int,
        type: (json['type'] as int? ?? 0) == 0
            ? AlbumType.original
            : AlbumType.taylorVersion,
        coverPath: json['coverPath'] as String? ?? '',
        intro: json['intro'] as String? ?? '',
        tracks: (json['tracks'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            const [],
        author: json['author'] as String? ?? '',
        time: json['time'] as String? ?? '',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'titleZh': titleZh,
        'year': year,
        'type': type == AlbumType.original ? 0 : 1,
        'coverPath': coverPath,
        'intro': intro,
        'tracks': tracks,
        'author': author,
        'time': time,
      };
}

class UserAlbumStore extends ChangeNotifier {
  static const String _kKey = 'user_albums';

  final List<UserAlbum> _albums = [];

  List<UserAlbum> get albums => List.unmodifiable(_albums);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kKey);
    _albums.clear();
    if (raw != null && raw.isNotEmpty) {
      try {
        final list = jsonDecode(Uri.decodeComponent(raw)) as List<dynamic>;
        _albums.addAll(list.map((e) => UserAlbum.fromJson(e as Map<String, dynamic>)));
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<UserAlbum> addAlbum({
    required String title,
    String titleZh = '',
    required int year,
    required AlbumType type,
    String coverPath = '',
    String intro = '',
    List<String> tracks = const [],
    String author = '',
  }) async {
    final now = DateTime.now();
    final album = UserAlbum(
      id: 'ua-${now.millisecondsSinceEpoch}',
      title: title.trim(),
      titleZh: titleZh.trim(),
      year: year,
      type: type,
      coverPath: coverPath,
      intro: intro.trim(),
      tracks: tracks,
      author: author,
      time: '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
    );
    _albums.insert(0, album);
    await _persist();
    notifyListeners();
    return album;
  }

  Future<void> removeAlbum(String id) async {
    _albums.removeWhere((e) => e.id == id);
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kKey,
      Uri.encodeComponent(jsonEncode(_albums.map((e) => e.toJson()).toList())),
    );
  }
}
