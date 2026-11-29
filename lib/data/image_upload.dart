import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'api_client.dart';
import 'auth_api.dart';

/// 把本机图片上传到后端，换取可跨设备访问的地址。
///
/// 只在配置了后端、且用户已登录时生效；上传失败时返回 null，
/// 调用方保留本地路径，界面不至于报错。
class ImageUploadService {
  ImageUploadService._();

  /// 单图上限，与后端 MAX_IMAGE_BYTES 保持一致
  static const int maxBytes = 6 * 1024 * 1024;

  static String _mimeOf(String path) {
    final p = path.toLowerCase();
    if (p.endsWith('.png')) return 'image/png';
    if (p.endsWith('.webp')) return 'image/webp';
    if (p.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  /// 上传单张图；已经是网络地址或内置资源时原样返回。
  static Future<String?> upload(String path) async {
    if (path.trim().isEmpty) return null;
    if (path.startsWith('http') || path.startsWith('assets/')) return path;
    if (!ApiConfig.hasBackend) return null;
    if ((ApiClient.instance.token ?? '').isEmpty) return null;

    try {
      final file = File(path);
      if (!file.existsSync()) return null;
      final length = await file.length();
      if (length <= 0 || length > maxBytes) {
        debugPrint('[upload] 跳过：文件过大或为空（$length bytes）');
        return null;
      }
      final bytes = await file.readAsBytes();
      final dataUrl = 'data:${_mimeOf(path)};base64,${base64Encode(bytes)}';

      final data = await ApiClient.instance.post('/api/upload', {'dataUrl': dataUrl});
      if (data is! Map) return null;
      final absolute = data['absoluteUrl']?.toString();
      if (absolute != null && absolute.isNotEmpty) return absolute;
      final rel = data['url']?.toString();
      if (rel != null && rel.isNotEmpty) return '${ApiConfig.baseUrl.trim()}$rel';
      return null;
    } on ApiException catch (e) {
      debugPrint('[upload] 失败：${e.message}');
      return null;
    } catch (e) {
      debugPrint('[upload] 异常：$e');
      return null;
    }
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
