import 'dart:typed_data';

/// Web 端自己弹文件选择框的结果。
///
/// 不走 image_picker 插件：插件在部分浏览器/系统组合下会拿不到可读字节，
/// 表现为「选完图格子是空的」或者「发布时提示图片没传上去」。
/// 这里直接用 <input type="file">，字节从一开始就握在手里。
class WebPickOutcome {
  /// 用来预览的 blob: 地址；失败时为 null
  final String? url;

  /// 真正要上传的字节（已按需压成 JPEG）
  final Uint8List? bytes;

  /// 字节对应的 mime
  final String? mime;

  /// 失败原因，可直接显示给用户
  final String? error;

  const WebPickOutcome({
    this.url,
    this.bytes,
    this.mime,
    this.error,
  });
}
