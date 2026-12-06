import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'image_mime.dart';
import 'image_prep.dart';

/// Web 端选图拿到的是 blob: URL，没有磁盘文件。
///
/// 直接把 blob 读成字节再上传，头像才能在网页端真正同步到账号
/// （之前 Web 端读不到字节，保存时只会失败）。
Future<PreparedImage?> prepareImageOnPlatform(String path) async {
  if (!path.startsWith('blob:') && !path.startsWith('data:')) return null;
  try {
    final res = await http.get(Uri.parse(path));
    if (res.statusCode >= 400 || res.bodyBytes.isEmpty) return null;
    final bytes = Uint8List.fromList(res.bodyBytes);
    final mime = sniffImageMime(bytes);
    if (mime == 'application/octet-stream') return null;
    return PreparedImage(bytes: bytes, mime: mime);
  } catch (_) {
    return null;
  }
}
