import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_api.dart';

/// 视频上传失败时抛这个，message 直接给用户看。
class VideoUploadException implements Exception {
  final String message;
  VideoUploadException(this.message);
  @override
  String toString() => message;
}

/// 把手机相册里的视频传到「投稿视频」Release，换一条公网直链回来。
///
/// 链路：
/// 1. GET /api/video/upload-config —— 用登录态换 GitHub 上传凭据
///    （token 存在 Netlify 环境变量里，不进 APK）
/// 2. 确保仓库里有个 `videos` release，没有就建一个
/// 3. POST uploads.github.com/.../assets —— 边读边传，不把整段视频读进内存
/// 4. 返回 browser_download_url，App 内可直接播放
class VideoUploader {
  static const Duration _configTimeout = Duration(seconds: 15);
  static const Duration _uploadTimeout = Duration(minutes: 20);

  /// 站内直传上限：实测 Netlify 请求体卡在 4.8MB 左右，留出 header 余量取 4.5MB。
  static const int siteMaxBytes = 4608 * 1024; // 4.5MB

  /// 走 GitHub 时的单文件上限，按移动网络友好收一收。
  static const int maxBytes = 300 * 1024 * 1024;

  static Future<String> upload(
    String path, {
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0);

    final prefs = await SharedPreferences.getInstance();
    final authToken = TokenStore(prefs).token;
    if (authToken == null || authToken.isEmpty) {
      throw VideoUploadException('先登录再上传视频');
    }
    if (!ApiConfig.configured) {
      throw VideoUploadException('App 没连上服务器，先检查网络');
    }

    // 网页版（iOS 加到主屏幕、电脑浏览器）拿不到真实文件路径，
    // 相册选中的其实是一个 blob: URL，只能整段读进内存。
    Uint8List? bytes;
    int size;
    if (kIsWeb) {
      try {
        final xf = XFile(path);
        bytes = await xf.readAsBytes();
      } catch (_) {
        throw VideoUploadException('浏览器读不到这个视频，重新选一次');
      }
      size = bytes.length;
    } else {
      final file = File(path);
      if (!await file.exists()) {
        throw VideoUploadException('找不到这个视频文件，重新选一次吧');
      }
      size = await file.length();
    }

    if (size == 0) throw VideoUploadException('这个视频是空的');
    if (size > maxBytes) {
      throw VideoUploadException('视频太大了，先剪到 300MB 以内再传');
    }

    // 4.5MB 以内的短片段直接放站内，零配置、不用任何第三方账号
    if (size <= siteMaxBytes) {
      final data = bytes ?? await File(path).readAsBytes();
      return _uploadToSite(data, authToken, path, onProgress);
    }

    if (kIsWeb) {
      throw VideoUploadException('网页版只能传 4.5MB 以内，先用剪映压一下');
    }
    final file = File(path);

    // 1. 换凭据
    late final Map<String, dynamic> config;
    try {
      final res = await http.get(
        ApiConfig.url('/api/video/upload-config'),
        headers: {
          'Accept': 'application/json',
          'Authorization': 'Bearer $authToken',
        },
      ).timeout(_configTimeout);
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (res.statusCode != 200) {
        throw VideoUploadException(
          body is Map ? (body['message']?.toString() ?? '上传通道没打开') : '上传通道没打开',
        );
      }
      config = Map<String, dynamic>.from(body as Map);
    } on VideoUploadException {
      rethrow;
    } catch (_) {
      throw VideoUploadException('连不上服务器，过一会儿再试');
    }

    final repo = (config['repo'] ?? '').toString();
    final tag = (config['tag'] ?? 'videos').toString();
    final ghToken = (config['token'] ?? '').toString();
    if (repo.isEmpty || ghToken.isEmpty) {
      throw VideoUploadException('上传通道配置不完整，联系管理员');
    }

    final ghHeaders = {
      'Authorization': 'Bearer $ghToken',
      'Accept': 'application/vnd.github+json',
      'X-GitHub-Api-Version': '2022-11-28',
      'User-Agent': 'hi-swifties-app',
    };

    // 2. 找/建 release
    final releaseId = await _ensureRelease(repo, tag, ghHeaders);
    onProgress?.call(0.02);

    // 3. 传文件
    final ext = _extOf(path);
    final name =
        'v${DateTime.now().millisecondsSinceEpoch.toString()}${ext.isEmpty ? '.mp4' : ext}';
    final uri = Uri.parse(
      'https://uploads.github.com/repos/$repo/releases/$releaseId/assets'
      '?name=${Uri.encodeComponent(name)}',
    );

    final client = http.Client();
    try {
      final req = http.StreamedRequest('POST', uri);
      req.headers.addAll({
        'Authorization': 'Bearer $ghToken',
        'Accept': 'application/vnd.github+json',
        'Content-Type': 'application/octet-stream',
        'User-Agent': 'hi-swifties-app',
      });
      req.contentLength = size;

      var sent = 0;
      final pump = file.openRead().map((chunk) {
        sent += chunk.length;
        final p = sent / size;
        onProgress?.call(0.02 + p * 0.96);
        return chunk;
      }).pipe(req.sink);
      unawaited(pump.catchError((Object _) {}));

      final res = await client.send(req).timeout(_uploadTimeout);
      final text = await res.stream.bytesToString();
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw VideoUploadException(_ghError(text, res.statusCode));
      }
      final data = jsonDecode(text);
      final url = (data is Map ? data['browser_download_url'] : null)?.toString() ?? '';
      if (url.isEmpty) throw VideoUploadException('传上去了但没拿到链接，再试一次');
      onProgress?.call(1);
      return url;
    } on VideoUploadException {
      rethrow;
    } on TimeoutException {
      throw VideoUploadException('上传超时了，换个网好点的地方再试');
    } catch (e) {
      throw VideoUploadException('上传中断：$e');
    } finally {
      client.close();
    }
  }

  static Future<int> _ensureRelease(
    String repo,
    String tag,
    Map<String, String> headers,
  ) async {
    final getRes = await http
        .get(Uri.parse('https://api.github.com/repos/$repo/releases/tags/$tag'),
            headers: headers)
        .timeout(_configTimeout);
    if (getRes.statusCode == 200) {
      final data = jsonDecode(utf8.decode(getRes.bodyBytes));
      final id = data is Map ? data['id'] : null;
      if (id is int) return id;
    }

    final createRes = await http
        .post(
          Uri.parse('https://api.github.com/repos/$repo/releases'),
          headers: {...headers, 'Content-Type': 'application/json'},
          body: jsonEncode({
            'tag_name': tag,
            'name': '投稿视频',
            'body': 'Hi, Swifties 用户投稿视频（App 内直传）',
            'draft': false,
            'prerelease': false,
          }),
        )
        .timeout(_configTimeout);
    if (createRes.statusCode >= 200 && createRes.statusCode < 300) {
      final data = jsonDecode(utf8.decode(createRes.bodyBytes));
      final id = data is Map ? data['id'] : null;
      if (id is int) return id;
    }
    throw VideoUploadException(
      _ghError(utf8.decode(createRes.bodyBytes), createRes.statusCode),
    );
  }

  static String _ghError(String raw, int status) {
    String msg = '';
    try {
      final data = jsonDecode(raw);
      if (data is Map) msg = (data['message'] ?? '').toString();
    } catch (_) {}
    if (status == 401 || status == 403) {
      return '上传凭据过期了，找管理员换一个（${msg.isEmpty ? status : msg}）';
    }
    if (status == 422) return '这个视频已经传过了，换个文件试试';
    return '上传失败（$status${msg.isEmpty ? '' : ' $msg'}）';
  }

  static String _extOf(String path) {
    final i = path.lastIndexOf('.');
    if (i < 0 || i < path.length - 6) return '';
    final ext = path.substring(i).toLowerCase();
    return ext;
  }

  static Future<String> _uploadToSite(
    Uint8List bytes,
    String authToken,
    String path,
    void Function(double)? onProgress,
  ) async {
    onProgress?.call(0.35);
    try {
      final res = await http
          .post(
            ApiConfig.url('/api/video/upload'),
            headers: {
              'Accept': 'application/json',
              'Content-Type': _mimeOf(path),
              'Authorization': 'Bearer $authToken',
            },
            body: bytes,
          )
          .timeout(const Duration(minutes: 3));
      String message = '';
      String url = '';
      try {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data is Map) {
          message = (data['message'] ?? '').toString();
          url = (data['url'] ?? '').toString();
        }
      } catch (_) {}
      if (res.statusCode == 413) {
        throw VideoUploadException('这段视频超过了 4.5MB，剪到 15 秒左右再传');
      }
      if (res.statusCode != 200 || url.isEmpty) {
        throw VideoUploadException(
          message.isEmpty ? '上传失败（${res.statusCode}）' : message,
        );
      }
      onProgress?.call(1);
      return _absolute(url);
    } on VideoUploadException {
      rethrow;
    } on TimeoutException {
      throw VideoUploadException('上传超时了，换个网络再试');
    } catch (_) {
      throw VideoUploadException('上传中断，先检查网络');
    }
  }

  static String _absolute(String path) {
    if (path.startsWith('http')) return path;
    final base = ApiConfig.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return '$base$path';
  }

  static String _mimeOf(String path) {
    final ext = _extOf(path);
    switch (ext) {
      case '.webm':
        return 'video/webm';
      case '.mov':
        return 'video/quicktime';
      default:
        return 'video/mp4';
    }
  }
}
