import 'dart:typed_data';

/// Web 平台：选图返回的是 blob: URL，没有本地磁盘文件。
///
/// 浏览器端图片本来就能直接显示，不需要再上传换取网络地址，
/// 因此这里直接返回 null，让调用方保留原路径。
Future<Uint8List?> readLocalBytes(String path, {int? maxBytes}) async {
  return null;
}
