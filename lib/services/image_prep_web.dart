import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'image_mime.dart';
import 'web_image_pick.dart';
import 'image_prep.dart';

/// Web 端选图拿到的是 blob: URL，没有磁盘文件。
///
/// 这里做两件事：
/// 1. 把 blob 读成字节 —— 之前 Web 端拿不到字节，头像和配图根本传不上去；
/// 2. 用 canvas 把大图缩到长边 1600 以内、JPEG 质量 0.86，
///    iPhone 直出 4~5MB 的原图能压到 500KB 上下，弱网下上传快好几倍。
Future<PreparedImage?> prepareImageOnPlatform(String path) async {
  if (!path.startsWith('blob:') && !path.startsWith('data:')) return null;

  // 选图时已经把字节读好、顺手压过了，直接用，省一次 blob 反读
  final picked = cachedWebPickBytes(path);
  if (picked != null && picked.isNotEmpty) {
    var mime = cachedWebPickMime(path) ?? sniffImageMime(picked);
    if (mime == 'application/octet-stream') mime = 'image/jpeg';
    return PreparedImage(bytes: picked, mime: mime, path: path);
  }

  final raw = await _rawBytes(path);
  if (raw == null || raw.isEmpty) return null;
  final mime = sniffImageMime(raw);
  if (mime == 'application/octet-stream') return null;

  // 小图、动图直接原样上传：再压一次不划算，动图还会被压成静帧
  if (raw.length <= 1200 * 1024 || mime == 'image/gif') {
    return PreparedImage(bytes: raw, mime: mime);
  }

  final shrunk = await _shrink(path);
  if (shrunk != null && shrunk.isNotEmpty) {
    return PreparedImage(bytes: shrunk, mime: 'image/jpeg');
  }
  return PreparedImage(bytes: raw, mime: mime);
}

/// 用 canvas 逐级缩图，压到 1.2MB 以内就收手。
Future<Uint8List?> _shrink(String path) async {
  final img = await _load(path);
  if (img == null) return null;
  final w = img.naturalWidth ?? img.width ?? 0;
  final h = img.naturalHeight ?? img.height ?? 0;
  if (w <= 0 || h <= 0) return null;

  final longest = w > h ? w : h;
  for (final edge in <int>[1600, 1280, 1080, 900]) {
    final scale = edge >= longest ? 1.0 : edge / longest;
    final tw = (w * scale).round();
    final th = (h * scale).round();
    final canvas = html.CanvasElement(width: tw, height: th);
    canvas.context2D.drawImageScaled(img, 0, 0, tw, th);
    final dataUrl = canvas.toDataUrl('image/jpeg', 0.86);
    final comma = dataUrl.indexOf(',');
    if (comma < 0) continue;
    try {
      final bytes = _decodeBase64(dataUrl.substring(comma + 1));
      if (bytes.length <= 1200 * 1024 || edge == 900) return bytes;
    } catch (_) {}
  }
  return null;
}

Future<html.ImageElement?> _load(String path) {
  final c = Completer<html.ImageElement?>();
  final img = html.ImageElement();
  img.onLoad.listen((_) => c.complete(img));
  img.onError.listen((_) {
    if (!c.isCompleted) c.complete(null);
  });
  img.src = path;
  return c.future.timeout(const Duration(seconds: 15), onTimeout: () => null);
}

Future<Uint8List?> _rawBytes(String path) async {
  final c = Completer<Uint8List?>();
  final xhr = html.HttpRequest();
  xhr.open('GET', path);
  xhr.responseType = 'arraybuffer';
  xhr.onLoad.listen((_) {
    final r = xhr.response;
    if (r is ByteBuffer) {
      c.complete(Uint8List.view(r));
    } else {
      c.complete(null);
    }
  });
  xhr.onError.listen((_) {
    if (!c.isCompleted) c.complete(null);
  });
  xhr.send();
  return c.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
}

Uint8List _decodeBase64(String b64) {
  final bin = html.window.atob(b64);
  final out = Uint8List(bin.length);
  for (var i = 0; i < bin.length; i++) {
    out[i] = bin.codeUnitAt(i);
  }
  return out;
}
