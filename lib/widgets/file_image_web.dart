import 'package:flutter/material.dart';

/// Web 平台：浏览器里没有 file:// 路径，本地文件一律走 Image.network。
///
/// Flutter Web 选图返回的是 blob: URL，`Image.network` 可以直接渲染。
Widget? buildLocalFileImage(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  int? cacheWidth,
  Widget Function()? onError,
}) {
  if (path.trim().isEmpty) return null;
  return Image.network(
    path,
    width: width,
    height: height,
    fit: fit,
    cacheWidth: cacheWidth,
    errorBuilder: (_, __, ___) => onError?.call() ?? const SizedBox.shrink(),
  );
}
