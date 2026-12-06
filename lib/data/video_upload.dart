import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_api.dart';
import 'video_chunk_web.dart' if (dart.library.io) 'video_chunk_io.dart' as chunk;

/// 视频上传失败时抛这个，message 直接给用户看。
class VideoUploadException implements Exception {
  final String message;
  VideoUploadException(this.message);
  @override
  String toString() => message;
}

/// 把相册里的视频传到后端，换一条能直接播放的直链回来。
///
/// 现在只需要一个请求：`POST /api/video/upload`（原始二进制 + 登录态）。
/// 服务端自己判断尺寸——几 MB 的短片段存单文件，长视频按 8MB 分片存，
/// 播放时后端按 Range 拼回来；客户端不再需要 GitHub 令牌，网页版也能传长视频。
class VideoUploader {
  static const Duration _uploadTimeout = Duration(minutes: 20);

  /// 单条视频上限（与服务端 MAX_VIDEO_TOTAL 一致）
  static const int maxBytes = 60 * 1024 * 1024;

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

    // 网页版（iOS 加到主屏幕、电脑浏览器）：先把 Blob 切片逐片上传。
    // 切片能避开「整条视频读进内存」和「一次 60MB 断掉从头来」两个坑，
    // 服务端没有分片接口时才回退到下面的整段上传。
    if (kIsWeb) {
      try {
        final uploaded = await chunk.uploadInChunks(
          blobUrl: path,
          apiBase: ApiConfig.baseUrl,
          token: authToken,
          contentType: _mimeOf(path),
          onProgress: onProgress,
        );
        if (uploaded != null && uploaded.isNotEmpty) {
          onProgress?.call(1);
          return uploaded;
        }
      } on Exception catch (e) {
        throw VideoUploadException(
          e.toString().replaceFirst('Exception: ', ''),
        );
      }
    }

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
      throw VideoUploadException('视频超过 60MB，用剪映压到 720p 或者剪短一点再传');
    }

    final uri = ApiConfig.url('/api/video/upload');
    final headers = {
      'Accept': 'application/json',
      'Content-Type': _mimeOf(path),
      'Authorization': 'Bearer $authToken',
    };

    final client = http.Client();
    try {
      http.Response res;
      if (kIsWeb) {
        onProgress?.call(0.2);
        res = await client
            .post(uri, headers: headers, body: bytes)
            .timeout(_uploadTimeout);
        onProgress?.call(0.9);
      } else {
        final file = File(path);
        final req = http.StreamedRequest('POST', uri);
        req.headers.addAll(headers);
        req.contentLength = size;

        var sent = 0;
        final pump = file.openRead().map((chunk) {
          sent += chunk.length;
          if (size > 0) onProgress?.call((sent / size).clamp(0.0, 0.95));
          return chunk;
        }).pipe(req.sink);
        unawaited(pump.catchError((Object _) {}));

        res = await http.Response.fromStream(
          await client.send(req).timeout(_uploadTimeout),
        );
      }

      String message = '';
      String url = '';
      try {
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data is Map) {
          message = (data['message'] ?? '').toString();
          url = (data['url'] ?? '').toString();
        }
      } catch (_) {}

      if (res.statusCode == 401) {
        throw VideoUploadException('登录已过期，重新登录再传');
      }
      if (res.statusCode == 413) {
        throw VideoUploadException(message.isEmpty ? '这条视频太大了，压缩一下再传' : message);
      }
      if (res.statusCode != 200 || url.isEmpty) {
        throw VideoUploadException(
          message.isEmpty ? '上传失败（${res.statusCode}），过一会儿再试' : message,
        );
      }
      onProgress?.call(1);
      return _absolute(url);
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

  static String _absolute(String path) {
    if (path.startsWith('http')) return path;
    final base = ApiConfig.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return '$base$path';
  }

  static String _extOf(String path) {
    final i = path.lastIndexOf('.');
    if (i < 0 || i < path.length - 6) return '';
    return path.substring(i).toLowerCase();
  }

  static String _mimeOf(String path) {
    switch (_extOf(path)) {
      case '.webm':
        return 'video/webm';
      case '.mov':
        return 'video/quicktime';
      default:
        return 'video/mp4';
    }
  }
}
