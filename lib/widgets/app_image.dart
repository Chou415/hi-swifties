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

  /// 按控件显示尺寸解码，别让 1080×1920 的原图在 40px 的头像位上占内存。
  int? _cacheWidth(BuildContext context) {
    final w = width;
    // width 可能是 double.infinity（放在 Expanded / 铺满父级的场景），
    // 直接 (inf * dpr).round() 会抛 "Infinity or NaN toInt"，整个页面就变错误页。
    if (w == null || w <= 0 || !w.isFinite) return null;
    final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 2.0;
    final raw = w * dpr;
    if (!raw.isFinite || raw <= 0) return null;
    final px = raw.round();
    if (px >= 1080) return null; // 大图交给系统按需处理
    return px < 48 ? 48 : px;
  }

  /// 列表/卡片里显示尺寸很小，却要下整张 3MB 原图，是首屏慢的主因。
  /// 这里让服务端按需缩小（?w=），只对本站上传的图生效，外链原样返回。
  static String _thumbUrl(String url, int? px) {
    if (px == null || !url.contains('/uploads/') || url.contains('w=')) return url;
    const buckets = [240, 360, 480, 720, 960];
    final w = buckets.firstWhere((b) => b >= px, orElse: () => 960);
    final sep = url.contains('?') ? '&' : '?';
    return '$url${sep}w=$w';
  }

  Widget _build(BuildContext context) {
    final p = path;
    if (p == null || p.trim().isEmpty) return _placeholder(context);
    // blob: 是 Web 选图后的临时 URL，别叠加解码尺寸，避免个别浏览器解码失败
    final cw = p.startsWith('blob:') ? null : _cacheWidth(context);

    if (p.startsWith('http')) {
      final thumb = _thumbUrl(p, cw);
      return Image.network(
        thumb,
        width: width,
        height: height,
        fit: fit,
        cacheWidth: cw,
        // 服务端缩略图失败时退回原图，别直接显示占位图（用户会以为图挂了）
        errorBuilder: (_, __, ___) {
          if (thumb != p) {
            return Image.network(
              p,
              width: width,
              height: height,
              fit: fit,
              cacheWidth: cw,
              errorBuilder: (_, __, ___) => _placeholder(context),
            );
          }
          return _placeholder(context);
        },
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
      cacheWidth: cw,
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
