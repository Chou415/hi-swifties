import 'package:flutter/material.dart';

import 'file_image_web.dart' if (dart.library.io) 'file_image_io.dart';

/// 统一图片组件：同时支持 assets 静态资源、网络地址与本地文件路径。
class AppImage extends StatelessWidget {
  final String? path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final double radius;

  const AppImage({
    super.key,
    required this.path,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.radius = 0,
  });

  Widget _placeholder(BuildContext context) {
    return Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.primaryContainer,
      child: Icon(
        Icons.music_note,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
  }

  Widget _build(BuildContext context) {
    final p = path;
    if (p == null || p.trim().isEmpty) return _placeholder(context);

    if (p.startsWith('http')) {
      return Image.network(
        p,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _placeholder(context),
      );
    }
    if (p.startsWith('assets/')) {
      return Image.asset(
        p,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => _placeholder(context),
      );
    }
    final local = buildLocalFileImage(
      p,
      width: width,
      height: height,
      fit: fit,
      onError: () => _placeholder(context),
    );
    return local ?? _placeholder(context);
  }

  @override
  Widget build(BuildContext context) {
    final child = _build(context);
    if (radius <= 0) return child;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: child,
    );
  }
}
