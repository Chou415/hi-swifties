import 'dart:io';

import 'package:flutter/material.dart';

/// 非 Web 平台：读取本地文件并渲染。
Widget? buildLocalFileImage(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  int? cacheWidth,
  Widget Function()? onError,
}) {
  final file = File(path);
  if (!file.existsSync()) return null;
  return Image.file(
    file,
    width: width,
    height: height,
    fit: fit,
    cacheWidth: cacheWidth,
    errorBuilder: (_, __, ___) => onError?.call() ?? const SizedBox.shrink(),
  );
}
