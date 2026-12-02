import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// 一条本地草稿（帖子或视频）。
///
/// 草稿只存在本机，不发到社区；从「我的 → 稿件管理」可以继续编辑、重新发布或删掉。
class DraftItem {
  final String id;
  final String kind; // post | video
  final String title; // 帖子存正文首行；视频存标题
  final String content; // 帖子正文；视频简介
  final String tag; // 帖子分类；视频类型名
  final List<String> images; // 帖子配图；视频封面（单张）
  final String url; // 视频地址（外链或已上传直链）
  final Map<String, dynamic> extra; // 视频水印 / 字幕 / 拍摄参数等
  final DateTime updatedAt;

  const DraftItem({
    required this.id,
    required this.kind,
    required this.title,
    required this.content,
    required this.tag,
    required this.images,
    required this.url,
    required this.extra,
    required this.updatedAt,
  });

  factory DraftItem.fromJson(Map<String, dynamic> json) => DraftItem(
        id: json['id'] as String,
        kind: json['kind'] as String,
        title: json['title'] as String? ?? '',
        content: json['content'] as String? ?? '',
        tag: json['tag'] as String? ?? '',
        images: (json['images'] as List? ?? const []).cast<String>(),
        url: json['url'] as String? ?? '',
        extra: (json['extra'] as Map? ?? const {}).cast<String, dynamic>(),
        updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ??
            DateTime.now(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'title': title,
        'content': content,
        'tag': tag,
        'images': images,
        'url': url,
        'extra': extra,
        'updatedAt': updatedAt.toIso8601String(),
      };
}

/// 草稿本地仓库（单例）。纯本机读写，不经过后端。
class DraftStore {
  DraftStore._();
  static final DraftStore instance = DraftStore._();

  static const String _key = 'draft_items';

  Future<List<DraftItem>> _readAll() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = Uri.decodeComponent(raw);
      final list = jsonDecode(decoded) as List<dynamic>;
      return list
          .map((e) => DraftItem.fromJson((e as Map).cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeAll(List<DraftItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      Uri.encodeComponent(jsonEncode(items.map((e) => e.toJson()).toList())),
    );
  }

  Future<List<DraftItem>> _byKind(String kind) async {
    final all = await _readAll();
    final list = all.where((d) => d.kind == kind).toList();
    list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return list;
  }

  Future<List<DraftItem>> posts() => _byKind('post');
  Future<List<DraftItem>> videos() => _byKind('video');

  Future<DraftItem> _upsert(DraftItem draft) async {
    final all = await _readAll();
    final idx = all.indexWhere((d) => d.id == draft.id);
    if (idx >= 0) {
      all[idx] = draft;
    } else {
      all.add(draft);
    }
    await _writeAll(all);
    return draft;
  }

  /// 保存帖子草稿；传已有 id 则覆盖更新，否则新建一条。
  Future<DraftItem> savePostDraft({
    String? id,
    required String content,
    String? tag,
    String layout = 'auto',
    List<String> images = const [],
  }) async {
    final body = content.trim();
    final draft = DraftItem(
      id: id ?? 'draft-post-${DateTime.now().millisecondsSinceEpoch}',
      kind: 'post',
      title: body.isEmpty ? '未命名帖子' : body.split('\n').first,
      content: body,
      tag: tag ?? '专辑',
      images: images,
      url: '',
      extra: {'layout': layout},
      updatedAt: DateTime.now(),
    );
    return _upsert(draft);
  }

  /// 保存视频草稿。
  Future<DraftItem> saveVideoDraft({
    String? id,
    required String title,
    required String description,
    required String type,
    String cover = '',
    String url = '',
    String videoPath = '',
    Map<String, dynamic> extra = const {},
  }) async {
    final draft = DraftItem(
      id: id ?? 'draft-video-${DateTime.now().millisecondsSinceEpoch}',
      kind: 'video',
      title: title.trim().isEmpty ? '未命名视频' : title.trim(),
      content: description.trim(),
      tag: type,
      images: cover.isEmpty ? const [] : [cover],
      url: url,
      extra: {if (videoPath.isNotEmpty) 'videoPath': videoPath, ...extra},
      updatedAt: DateTime.now(),
    );
    return _upsert(draft);
  }

  Future<void> deleteDraft(String id) async {
    final all = await _readAll();
    all.removeWhere((d) => d.id == id);
    await _writeAll(all);
  }
}
