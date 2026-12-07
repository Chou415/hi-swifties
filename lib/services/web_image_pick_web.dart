import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

import 'image_mime.dart';
import 'web_pick_result.dart';

/// Web 端选图：直接弹系统文件选择框（<input type=file accept="image/*">）。
///
/// 为什么不用 image_picker：它的 Web 实现在某些浏览器里回的是 blob URL，
/// 再由 dart:html XHR 反读，环节一多就容易「选完没反应」。
/// 这里从 File 直接读字节，顺手把大图压成 JPEG，再把字节缓存在内存里，
/// 点发布时不用再读一次。
const int _targetBytes = 1200 * 1024;
const List<int> _edges = <int>[1600, 1280, 1080, 900];

final Map<String, Uint8List> _cacheBytes = <String, Uint8List>{};
final Map<String, String> _cacheMime = <String, String>{};
final List<String> _cacheOrder = <String>[];

Uint8List? cachedWebPickBytes(String path) => _cacheBytes[path];

String? cachedWebPickMime(String path) => _cacheMime[path];

void _remember(String url, Uint8List bytes, String mime) {
  _cacheBytes[url] = bytes;
  _cacheMime[url] = mime;
  _cacheOrder.add(url);
  while (_cacheOrder.length > 12) {
    final old = _cacheOrder.removeAt(0);
    _cacheBytes.remove(old);
    _cacheMime.remove(old);
  }
}

Future<WebPickOutcome?> pickImageOnWeb() async {
  final body = html.document.body;
  if (body == null) {
    return const WebPickOutcome(error: '页面还没准备好，刷新一下再试');
  }

  final input = html.FileUploadInputElement()..accept = 'image/*';
  input.style.display = 'none';
  body.append(input);

  final completer = Completer<WebPickOutcome?>();
  var finished = false;
  StreamSubscription<html.Event>? focusSub;

  void finish(WebPickOutcome? value) {
    if (finished) return;
    finished = true;
    focusSub?.cancel();
    try {
      input.remove();
    } catch (_) {}
    completer.complete(value);
  }

  input.onChange.listen((_) async {
    final files = input.files;
    if (files == null || files.isEmpty) {
      finish(null);
      return;
    }
    try {
      finish(await _prepare(files.first));
    } catch (e) {
      finish(WebPickOutcome(error: '读取这张图失败：$e'));
    }
  });

  // 用户点「取消」不会触发 change：窗口重新拿回焦点后等一下，没文件就算取消
  focusSub = html.window.onFocus.listen((_) {
    Timer(const Duration(milliseconds: 800), () {
      final files = input.files;
      if (!finished && (files == null || files.isEmpty)) finish(null);
    });
  });

  input.click();
  return completer.future.timeout(const Duration(minutes: 2), onTimeout: () {
    finish(null);
    return null;
  });
}

Future<WebPickOutcome> _prepare(html.File file) async {
  final raw = await _readFile(file);
  if (raw.isEmpty) return const WebPickOutcome(error: '这个文件是空的，换一张试试');

  final sniffed = sniffImageMime(raw);
  final declared = file.type.toLowerCase();
  var mime = sniffed == 'application/octet-stream' ? declared : sniffed;
  if (mime.isEmpty || mime == 'application/octet-stream') mime = 'image/jpeg';

  final directly = raw.length <= _targetBytes &&
      (mime == 'image/jpeg' ||
          mime == 'image/png' ||
          mime == 'image/webp' ||
          mime == 'image/gif');

  if (directly) {
    final url = html.Url.createObjectUrlFromBlob(html.Blob(<Object>[raw], mime));
    _remember(url, raw, mime);
    return WebPickOutcome(url: url, bytes: raw, mime: mime);
  }

  // 太大、或格式浏览器不一定认（HEIC/HEIF），统一走 canvas 转 JPEG
  final srcUrl =
      html.Url.createObjectUrlFromBlob(html.Blob(<Object>[raw], mime));
  Uint8List? jpeg;
  try {
    jpeg = await _toJpeg(srcUrl);
  } finally {
    html.Url.revokeObjectUrl(srcUrl);
  }

  if (jpeg == null || jpeg.isEmpty) {
    if (mime == 'image/heic' || mime == 'image/heif') {
      return const WebPickOutcome(
        error: 'iPhone 的 HEIC 原图浏览器解不开，拍照时选「兼容性最佳」或换一张 JPG',
      );
    }
    // 浏览器解不开但体积不大：原样上传，让服务端存
    if (raw.length <= _targetBytes) {
      final url = html.Url.createObjectUrlFromBlob(html.Blob(<Object>[raw], mime));
      _remember(url, raw, mime);
      return WebPickOutcome(url: url, bytes: raw, mime: mime);
    }
    return const WebPickOutcome(error: '这张图太大且压缩失败，换一张或先裁剪一下');
  }

  final url = html.Url.createObjectUrlFromBlob(html.Blob(<Object>[jpeg], 'image/jpeg'));
  _remember(url, jpeg, 'image/jpeg');
  return WebPickOutcome(url: url, bytes: jpeg, mime: 'image/jpeg');
}

Future<Uint8List> _readFile(html.File file) {
  final completer = Completer<Uint8List>();
  final reader = html.FileReader();
  reader.onLoad.listen((_) {
    final result = reader.result;
    if (result is ByteBuffer) {
      completer.complete(Uint8List.view(result));
    } else if (result is Uint8List) {
      completer.complete(result);
    } else {
      completer.complete(Uint8List(0));
    }
  });
  reader.onError.listen((_) {
    if (!completer.isCompleted) completer.complete(Uint8List(0));
  });
  reader.readAsArrayBuffer(file);
  return completer.future.timeout(const Duration(seconds: 30), onTimeout: () {
    if (!completer.isCompleted) completer.complete(Uint8List(0));
    return Uint8List(0);
  });
}

Future<Uint8List?> _toJpeg(String srcUrl) async {
  final img = await _loadImage(srcUrl);
  if (img == null) return null;
  final w = img.naturalWidth ?? img.width ?? 0;
  final h = img.naturalHeight ?? img.height ?? 0;
  if (w <= 0 || h <= 0) return null;

  final longest = w > h ? w : h;
  for (final edge in _edges) {
    final scale = edge >= longest ? 1.0 : edge / longest;
    final tw = (w * scale).round();
    final th = (h * scale).round();
    final canvas = html.CanvasElement(width: tw, height: th);
    canvas.context2D.drawImageScaled(img, 0, 0, tw, th);
    final blob = await canvas.toBlob('image/jpeg');
    if (blob == null) continue;
    final bytes = await _readBlob(blob);
    if (bytes.isEmpty) continue;
    if (bytes.length <= _targetBytes || edge == _edges.last) return bytes;
  }
  return null;
}

Future<html.ImageElement?> _loadImage(String url) {
  final completer = Completer<html.ImageElement?>();
  final img = html.ImageElement();
  img.onLoad.listen((_) => completer.complete(img));
  img.onError.listen((_) {
    if (!completer.isCompleted) completer.complete(null);
  });
  img.src = url;
  return completer.future.timeout(const Duration(seconds: 20), onTimeout: () {
    if (!completer.isCompleted) completer.complete(null);
    return null;
  });
}

Future<Uint8List> _readBlob(html.Blob blob) {
  final completer = Completer<Uint8List>();
  final reader = html.FileReader();
  reader.onLoad.listen((_) {
    final result = reader.result;
    if (result is ByteBuffer) {
      completer.complete(Uint8List.view(result));
    } else if (result is Uint8List) {
      completer.complete(result);
    } else {
      completer.complete(Uint8List(0));
    }
  });
  reader.onError.listen((_) {
    if (!completer.isCompleted) completer.complete(Uint8List(0));
  });
  reader.readAsArrayBuffer(blob);
  return completer.future.timeout(const Duration(seconds: 20), onTimeout: () {
    if (!completer.isCompleted) completer.complete(Uint8List(0));
    return Uint8List(0);
  });
}
