import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../services/diag_log.dart';
import '../services/image_mime.dart';
import '../services/image_prep.dart';
import 'api_client.dart';
import 'auth_api.dart';
import 'local_bytes_web.dart' if (dart.library.io) 'local_bytes_io.dart';

/// 把本机图片上传到后端，换取可跨设备访问的地址。
///
/// 只在配置了后端、且用户已登录时生效；上传失败时返回 null，
/// 调用方保留本地路径，界面不至于报错。
class ImageUploadService {
  ImageUploadService._();

  /// 单图上限，与后端 MAX_UPLOAD 保持一致
  static const int maxBytes = 5 * 1024 * 1024;

  /// 上传要等后端写进 GitHub，慢的时候十几秒很正常，默认 15 秒的接口超时不够用
  static const Duration uploadTimeout = Duration(seconds: 90);

  /// 最近一次上传失败的原因，给界面直接展示（不要只说“网络问题”）
  static String? lastError;

  static String _mimeOf(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.png')) return 'image/png';
    if (p.endsWith('.webp')) return 'image/webp';
    if (p.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  /// 当前是否具备上传条件（连得上后端且已登录）
  static bool get canUpload =>
      ApiConfig.hasBackend && (ApiClient.instance.token ?? '').isNotEmpty;

  /// 返回结果里是否还有没换成网络地址的本机路径
  static bool hasLocal(List<String> paths) => paths.any((p) =>
      p.trim().isNotEmpty && !p.startsWith('http') && !p.startsWith('assets/'));

  /// 上传单张图；已经是网络地址或内置资源时原样返回。
  static Future<String?> upload(String path) async {
    lastError = null;
    if (path.trim().isEmpty) return null;
    if (path.startsWith('http') || path.startsWith('assets/')) return path;
    if (!ApiConfig.hasBackend) {
      lastError = '没有配置服务器地址';
      return null;
    }
    if ((ApiClient.instance.token ?? '').isEmpty) {
      lastError = '登录状态已失效，请重新登录';
      return null;
    }

    // 先规整：Web 端 blob 本来读不到字节，这里顺带把大图缩到 1.2MB 以内，
    // iPhone 直出的几 MB 原图不用整张往上怼，弱网快很多。
    final prepared = await prepareImageForUpload(path);
    if (prepared != null && prepared.bytes.isNotEmpty) {
      return uploadBytes(prepared.bytes, mime: prepared.mime);
    }

    final bytes = await readLocalBytes(path, maxBytes: maxBytes);
    if (bytes == null || bytes.isEmpty) {
      lastError = '读不到这张图，或文件超过 ${maxBytes ~/ (1024 * 1024)} MB';
      DiagLog.add('upload', lastError!);
      return null;
    }
    // 路径后缀不可信（iOS 的 HEIC 会被取名 .jpg），按真实字节判断
    final sniffed = sniffImageMime(bytes);
    final mime = sniffed == 'application/octet-stream' ? _mimeOf(path) : sniffed;
    return uploadBytes(bytes, mime: mime);
  }

  /// 直接上传原始字节，[mime] 决定服务端保存的扩展名。
  static Future<String?> uploadBytes(Uint8List bytes, {String mime = 'image/jpeg'}) async {
    lastError = null;
    if (bytes.isEmpty) {
      lastError = '图片内容为空';
      return null;
    }
    if (bytes.length > maxBytes) {
      lastError = '图片超过 ${maxBytes ~/ (1024 * 1024)} MB';
      return null;
    }
    if (!ApiConfig.hasBackend) {
      lastError = '没有配置服务器地址';
      return null;
    }
    if ((ApiClient.instance.token ?? '').isEmpty) {
      lastError = '登录状态已失效，请重新登录';
      return null;
    }

    final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';

    // 优先 multipart 直传：体积不膨胀 25%，弱网少一半上传时间；
    // 老服务端没有这个接口会自动退回 base64 JSON。
    if (_multipart) {
      final viaForm = await _uploadMultipart(bytes);
      if (viaForm != null) return viaForm;
    }

    final url = await _uploadBase64(dataUrl);
    if (url == null && lastError != null) DiagLog.add('upload', lastError!);
    return url;
  }

  /// 服务端是否支持 multipart 直传（遇到 404 就本次进程内不再尝试）
  static bool _multipart = true;

  static Map<String, String> _headers() => {
        'Accept': 'application/json',
        'Authorization': 'Bearer ${ApiClient.instance.token ?? ''}',
      };

  static String _urlFrom(Map data) {
    final absolute = data['absoluteUrl']?.toString();
    if (absolute != null && absolute.isNotEmpty) return absolute;
    final rel = data['url']?.toString() ?? '';
    if (rel.isEmpty) return '';
    final base = ApiConfig.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    return '$base$rel';
  }

  static String _messageOf(http.Response res) {
    try {
      final data = jsonDecode(utf8.decode(res.bodyBytes));
      if (data is Map && data['message'] != null) return data['message'].toString();
    } catch (_) {}
    return '服务器返回 ${res.statusCode}';
  }

  static Future<String?> _uploadMultipart(Uint8List bytes) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final req = http.MultipartRequest(
          'POST',
          ApiConfig.url('/api/upload/file'),
        );
        req.headers.addAll(_headers());
        req.files.add(http.MultipartFile.fromBytes(
          'file',
          bytes,
          filename: 'upload.bin',
        ));
        final streamed = await req.send().timeout(uploadTimeout);
        final res = await http.Response.fromStream(streamed);
        if (res.statusCode == 404 || res.statusCode == 405 || res.statusCode == 501) {
          _multipart = false;
          return null;
        }
        if (res.statusCode == 401) {
          lastError = '登录状态已失效，请重新登录';
          return null;
        }
        if (res.statusCode >= 400) {
          lastError = _messageOf(res);
          if (res.statusCode == 400 || res.statusCode == 413) return null;
          await Future<void>.delayed(Duration(seconds: 1 + attempt));
          continue;
        }
        final data = jsonDecode(utf8.decode(res.bodyBytes));
        if (data is! Map) continue;
        final url = _urlFrom(data);
        if (url.isNotEmpty) return url;
      } on TimeoutException {
        lastError = '上传超时，换网再试一次';
      } catch (e) {
        debugPrint('[upload] multipart 第 ${attempt + 1} 次异常：$e');
        lastError = '网络异常：$e';
        await Future<void>.delayed(Duration(seconds: 1 + attempt));
      }
    }
    return null;
  }

  static Future<String?> _uploadBase64(String dataUrl) async {
    // 免费实例冷启动 + 写 GitHub 有两次往返，失败多半是卡在超时，重试一次基本能过
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final data = await ApiClient.instance.post(
          '/api/upload',
          {'dataUrl': dataUrl},
          uploadTimeout,
        );
        if (data is! Map) continue;
        final url = _urlFrom(data);
        if (url.isNotEmpty) return url;
      } on ApiException catch (e) {
        debugPrint('[upload] 第 ${attempt + 1} 次失败：${e.message}');
        lastError = e.message;
        if (e.statusCode == 401) {
          lastError = '登录状态已失效，请重新登录';
          break;
        }
        if (e.statusCode == 400 || e.statusCode == 413) break;
        await Future<void>.delayed(Duration(seconds: 1 + attempt));
      } catch (e) {
        debugPrint('[upload] 第 ${attempt + 1} 次异常：$e');
        lastError = '网络异常：$e';
        await Future<void>.delayed(Duration(seconds: 1 + attempt));
      }
    }
    lastError ??= '服务器没有返回图片地址';
    DiagLog.add('upload', lastError!);
    return null;
  }

  /// 批量上传（限制并发，默认 3 张同时传）。
  ///
  /// 返回长度与 [paths] 一致、顺序不变；单张失败保留原路径。
  /// [onProgress] 回调 (已传完张数, 待传总张数)，可用于展示「上传中 2/3」。
  static Future<List<String>> uploadAll(
    List<String> paths, {
    void Function(int done, int total)? onProgress,
    int concurrency = 3,
  }) async {
    final result = List<String>.from(paths);
    final pending = <int>[
      for (var i = 0; i < paths.length; i++)
        if (!paths[i].startsWith('http') && !paths[i].startsWith('assets/')) i,
    ];
    if (pending.isEmpty) return result;

    final total = pending.length;
    var done = 0;
    onProgress?.call(0, total);

    var cursor = 0;
    Future<void> worker() async {
      while (true) {
        final slot = cursor++;
        if (slot >= pending.length) return;
        final index = pending[slot];
        final url = await upload(paths[index]);
        if (url != null) result[index] = url;
        done += 1;
        onProgress?.call(done, total);
      }
    }

    final lanes = concurrency.clamp(1, total).toInt();
    await Future.wait([for (var i = 0; i < lanes; i++) worker()]);
    return result;
  }
}
