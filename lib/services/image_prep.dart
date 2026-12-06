import 'package:flutter/foundation.dart';

import 'image_prep_web.dart' if (dart.library.io) 'image_prep_io.dart' as impl;

/// 上传前的图片规整结果。
///
/// [bytes] 与 [mime] 是真正要上传的内容；[path] 是写到本地（iOS/Android 的
/// 临时目录）的可预览文件，Web 端为 null（浏览器本来就能直接显示 blob）。
class PreparedImage {
  final Uint8List bytes;
  final String mime;
  final String? path;

  const PreparedImage({required this.bytes, required this.mime, this.path});
}

/// 把刚选好的图片规整成「一定能被服务器和其他设备读懂」的字节。
///
/// - iOS 相册里常见 HEIC/HEIF，手机自己能显示，但服务端只按 mime 存扩展名，
///   存成 .jpg 的 HEIC 在安卓和网页端就是一张裂图 —— 这里转成 PNG。
/// - 超过体积上限时按长边逐级缩小，保证网络差的时候也不至于传到一半断掉。
Future<PreparedImage?> prepareImageForUpload(String path) async {
  if (kIsWeb) return impl.prepareImageOnPlatform(path);
  return impl.prepareImageOnPlatform(path);
}
