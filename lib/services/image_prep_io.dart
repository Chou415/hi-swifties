import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'image_mime.dart';
import 'image_prep.dart';

/// 规整后的目标体积：头像、配图都在这个量级就够清晰，传输也快。
const int _kTargetBytes = 1200 * 1024;

/// 原始文件读取上限，超过直接判定失败，避免一次读进内存把低端机拖死。
const int _kReadLimit = 24 * 1024 * 1024;

Future<PreparedImage?> prepareImageOnPlatform(String path) async {
  final file = File(path);
  if (!file.existsSync()) return null;

  Uint8List bytes;
  try {
    final len = await file.length();
    if (len <= 0 || len > _kReadLimit) return null;
    bytes = await file.readAsBytes();
  } catch (_) {
    return null;
  }

  var mime = sniffImageMime(bytes);
  final needTranscode = mime == 'image/heic' ||
      mime == 'application/octet-stream' ||
      bytes.length > _kTargetBytes;
  if (!needTranscode) {
    return PreparedImage(bytes: bytes, mime: mime, path: path);
  }

  final jpegOrPng = mime == 'image/jpeg' || mime == 'image/png';
  for (final edge in <int>[1400, 1100, 900, 720]) {
    final out = await _toPng(bytes, edge);
    if (out == null) continue;
    // 原本就是 JPEG/PNG 且转码反而更大时，保留原图更划算（也保住 EXIF 方向）
    if (jpegOrPng && bytes.length <= _kTargetBytes) {
      return PreparedImage(bytes: bytes, mime: mime, path: path);
    }
    if (out.length <= _kTargetBytes || edge == 720) {
      final saved = await _writeTemp(out);
      return PreparedImage(bytes: out, mime: 'image/png', path: saved ?? path);
    }
  }
  // 转码不成（系统解码器不支持）就原样上传，至少让调用方拿到明确的失败点
  return PreparedImage(bytes: bytes, mime: mime == 'application/octet-stream' ? 'image/jpeg' : mime, path: path);
}

/// 用系统解码器重新编成 PNG。iOS 系统能解码 HEIC，安卓侧拿到的是 JPEG/PNG，
/// 这一步对它们都成立；Web 端不走这个分支。
Future<Uint8List?> _toPng(Uint8List src, int edge) async {
  try {
    final codec = await ui.instantiateImageCodec(src, targetWidth: edge);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    codec.dispose();
    if (data == null) return null;
    return data.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

Future<String?> _writeTemp(Uint8List bytes) async {
  try {
    final dir = await Directory.systemTemp.createTemp('hs_img_');
    final f = File('${dir.path}/upload.png');
    await f.writeAsBytes(bytes, flush: true);
    return f.path;
  } catch (_) {
    return null;
  }
}
