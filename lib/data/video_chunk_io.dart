/// 非 Web 平台（安卓/iOS App）：没有 blob URL，也不需要分片，
/// 交给 video_upload.dart 里的文件流式上传处理。
Future<String?> uploadInChunks({
  required String blobUrl,
  required String apiBase,
  required String token,
  required String contentType,
  void Function(double)? onProgress,
}) async {
  return null;
}
