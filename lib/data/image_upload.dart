import 'dart:convert';

import 'package:flutter/foundation.dart';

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
    if (path.trim().isEmpty) return null;
    if (path.startsWith('http') || path.startsWith('assets/')) return path;
    if (!ApiConfig.hasBackend) return null;
    if ((ApiClient.instance.token ?? '').isEmpty) return null;

    final bytes = await readLocalBytes(path, maxBytes: maxBytes);
    if (bytes == null || bytes.isEmpty) {
      debugPrint('[upload] 跳过：文件不可读、为空或超出上限');
      return null;
    }
    final dataUrl = 'data:${_mimeOf(path)};base64,${base64Encode(bytes)}';

    // 免费实例冷启动 + 写 GitHub 有两次往返，失败多半是卡在超时，重试一次基本能过
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final data = await ApiClient.instance.post(
          '/api/upload',
          {'dataUrl': dataUrl},
          uploadTimeout,
        );
        if (data is! Map) continue;
        final absolute = data['absoluteUrl']?.toString();
        if (absolute != null && absolute.isNotEmpty) return absolute;
        final rel = data['url']?.toString();
        if (rel != null && rel.isNotEmpty) {
          final base = ApiConfig.baseUrl.trim().replaceAll(RegExp(r'/+$'), '');
          return '$base$rel';
        }
      } on ApiException catch (e) {
        debugPrint('[upload] 第 ${attempt + 1} 次失败：${e.message}');
        if (e.statusCode == 400 || e.statusCode == 413) break;
        await Future<void>.delayed(Duration(seconds: 1 + attempt));
      } catch (e) {
        debugPrint('[upload] 第 ${attempt + 1} 次异常：$e');
        await Future<void>.delayed(Duration(seconds: 1 + attempt));
      }
    }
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
