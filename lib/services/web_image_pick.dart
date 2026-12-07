import 'dart:typed_data';

import 'web_image_pick_stub.dart'
    if (dart.library.html) 'web_image_pick_web.dart' as impl;
import 'web_pick_result.dart';

export 'web_pick_result.dart';

/// 网页端专用的选图：直接弹 <input type="file">，不经过 image_picker。
/// 非 Web 平台返回 null（调用方本来也不会走到这里）。
Future<WebPickOutcome?> pickImageOnWeb() => impl.pickImageOnWeb();

/// 选图时已经读好的字节，上传时直接拿，不用再从 blob URL 反读。
Uint8List? cachedWebPickBytes(String path) => impl.cachedWebPickBytes(path);

/// 与字节配套的 mime。
String? cachedWebPickMime(String path) => impl.cachedWebPickMime(path);
