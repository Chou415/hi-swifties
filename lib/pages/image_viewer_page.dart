import 'package:flutter/material.dart';

import '../services/native_bridge.dart';
import '../widgets/app_image.dart';

/// 全屏图片查看器：双指缩放、左右滑动、保存本地图片。
class ImageViewerPage extends StatefulWidget {
  final List<String> paths;
  final int initialIndex;

  const ImageViewerPage({
    super.key,
    required this.paths,
    this.initialIndex = 0,
  });

  @override
  State<ImageViewerPage> createState() => _ImageViewerPageState();
}

class _ImageViewerPageState extends State<ImageViewerPage> {
  late final PageController _controller;
  late int _index;

  bool get _isLocal =>
      !_current.startsWith('http') && !_current.startsWith('assets/');

  String get _current => widget.paths[_index];

  @override
  void initState() {
    super.initState();
    _index = widget.initialIndex.clamp(0, widget.paths.length - 1);
    _controller = PageController(initialPage: _index);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_isLocal) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('网络/内置图片暂不支持保存')));
      return;
    }
    final path = await NativeBridge.saveToGallery(path: _current);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(path == null ? '保存失败' : '已保存到系统相册')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1} / ${widget.paths.length}'),
        actions: [
          IconButton(
            tooltip: '保存图片',
            onPressed: _save,
            icon: const Icon(Icons.save_alt),
          ),
        ],
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.paths.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) => InteractiveViewer(
          maxScale: 4,
          minScale: 1,
          child: Center(
            child: AppImage(
              path: widget.paths[i],
              fit: BoxFit.contain,
            ),
          ),
        ),
      ),
    );
  }
}
