import 'dart:io' show File;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// 按图片真实宽高比渲染的图片组件。
///
/// - 自动解析网络 / 资源 / 本地 / blob 图片的原始尺寸，不再把横图竖图都裁成固定条；
/// - [fit] = [BoxFit.cover] 时用真实比例的盒子装（比例一致，基本不裁剪）；
/// - [fit] = [BoxFit.contain] 时完整显示整张图；
/// - [maxHeight] 可限制超长图（如长截图）的最大高度，超出部分按 contain 留边。
class AdaptivePhoto extends StatefulWidget {
  final String path;
  final BoxFit fit;
  final double? maxHeight;
  final double radius;

  /// 解码完成前的占位宽高比（如卡片已知投稿画幅），避免高度跳动
  final double? initialAspectRatio;
  final Widget? placeholder;

  const AdaptivePhoto({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.maxHeight,
    this.radius = 0,
    this.initialAspectRatio,
    this.placeholder,
  });

  @override
  State<AdaptivePhoto> createState() => _AdaptivePhotoState();
}

class _AdaptivePhotoState extends State<AdaptivePhoto> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;

  ImageProvider? _providerOf(String p) {
    if (p.trim().isEmpty) return null;
    if (p.startsWith('http') || p.startsWith('blob:')) {
      return NetworkImage(p);
    }
    if (p.startsWith('assets/')) return AssetImage(p);
    if (kIsWeb) return NetworkImage(p);
    final f = File(p);
    if (f.existsSync()) return FileImage(f);
    return null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant AdaptivePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _resolve();
  }

  void _resolve() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
    _info = null;
    final provider = _providerOf(widget.path);
    if (provider == null) return;
    final config = createLocalImageConfiguration(context);
    _stream = provider.resolve(config);
    _listener = ImageStreamListener(
      (info, _) {
        if (!mounted) return;
        setState(() => _info = info);
      },
      onError: (_, __) {
        if (mounted) setState(() => _info = null);
      },
    );
    _stream!.addListener(_listener!);
  }

  @override
  void dispose() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    super.dispose();
  }

  Widget _fallback(BuildContext context, double height) {
    return SizedBox(
      height: height,
      child: widget.placeholder ??
          Container(
            color: Theme.of(context).colorScheme.primaryContainer,
            alignment: Alignment.center,
            child: const Icon(Icons.image_outlined, color: Colors.white54),
          ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = _providerOf(widget.path);
    final info = _info;
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth.isFinite ? constraints.maxWidth : 320.0;

        if (provider == null || info == null) {
          var h = widget.maxHeight ?? 200.0;
          final ar = widget.initialAspectRatio;
          if (ar != null && ar > 0) {
            h = w / ar;
            if (widget.maxHeight != null && h > widget.maxHeight!) {
              h = widget.maxHeight!;
            }
          }
          return _fallback(context, h);
        }

        final ar = info.image.width / info.image.height;
        var h = w / ar;
        if (widget.maxHeight != null && h > widget.maxHeight!) {
          h = widget.maxHeight!;
        }
        final body = SizedBox(
          width: w,
          height: h,
          child: Image(
            image: provider,
            fit: widget.fit == BoxFit.cover ? BoxFit.cover : BoxFit.contain,
            gaplessPlayback: true,
            errorBuilder: (_, __, ___) =>
                widget.placeholder ??
                Container(
                  color: Theme.of(context).colorScheme.primaryContainer,
                ),
          ),
        );

        if (widget.radius > 0) {
          return ClipRRect(
              borderRadius: BorderRadius.circular(widget.radius), child: body);
        }
        return body;
      },
    );
  }
}
