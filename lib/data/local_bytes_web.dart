import 'dart:async';
import 'dart:html' as html;
import 'dart:typed_data';

/// Web 平台：选图返回的是 blob: URL，没有本地磁盘文件。
///
/// 直接从同源 blob 读成字节 —— 之前这里恒返回 null，
/// 导致网页端头像、配图全都「读不到」，上传必然失败。
Future<Uint8List?> readLocalBytes(String path, {int? maxBytes}) async {
  if (!path.startsWith('blob:') && !path.startsWith('data:')) return null;
  final c = Completer<Uint8List?>();
  final xhr = html.HttpRequest();
  xhr.open('GET', path);
  xhr.responseType = 'arraybuffer';
  xhr.onLoad.listen((_) {
    final r = xhr.response;
    if (r is ByteBuffer) {
      final bytes = Uint8List.view(r);
      if (maxBytes != null && bytes.length > maxBytes) {
        c.complete(null);
      } else {
        c.complete(bytes);
      }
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
