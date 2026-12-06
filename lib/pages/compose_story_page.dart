import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../data/image_upload.dart';
import '../main.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../widgets/app_image.dart';

/// 发故事：一张图 + 一句话，24 小时后自动消失。
class ComposeStoryPage extends StatefulWidget {
  const ComposeStoryPage({super.key});

  @override
  State<ComposeStoryPage> createState() => _ComposeStoryPageState();
}

class _ComposeStoryPageState extends State<ComposeStoryPage> {
  final _textController = TextEditingController();
  String? _imagePath;
  bool _busy = false;
  String _hint = '发布中…';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _pick());
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final path = await NativeBridge.pickImage();
    if (!mounted) return;
    if (path == null) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _imagePath = path);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _publish() async {
    final path = _imagePath;
    if (path == null || path.isEmpty) {
      _toast('先选一张图片');
      return;
    }
    final provider = ListenableProvider.of(context);
    final auth = provider.auth;
    if (auth.usingBackend && !auth.isLoggedIn) {
      _toast('登录后才能发故事');
      return;
    }

    setState(() {
      _busy = true;
      _hint = '上传图片…';
    });

    String? remote;
    try {
      remote = await ImageUploadService.upload(path);
    } catch (e) {
      debugPrint('[故事] 上传失败：$e');
    }
    if (remote == null || !remote.startsWith('http')) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('图片没传上去：${ImageUploadService.lastError ?? '网络异常'}');
      return;
    }

    if (!mounted) return;
    setState(() => _hint = '发布中…');
    try {
      await provider.stories.publish(
        mediaUrl: remote,
        text: _textController.text.trim(),
      );
      await provider.user.addPoints(3, '发布故事');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('发布失败：${e.message}');
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('发布失败：$e');
      return;
    }

    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final image = _imagePath;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (image != null)
            AppImage(path: image, fit: BoxFit.contain)
          else
            const Center(
              child: CircularProgressIndicator(color: Colors.white70),
            ),

          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x99000000), Color(0x00000000), Color(0xCC000000)],
                stops: [0, 0.3, 1],
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                      const Spacer(),
                      Text(
                        '24 小时后消失',
                        style: TextStyle(color: Colors.white.withValues(alpha: 0.7), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                  child: TextField(
                    controller: _textController,
                    maxLength: 200,
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '说点什么…',
                      hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                      border: InputBorder.none,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Row(
                    children: [
                      TextButton.icon(
                        onPressed: _busy ? null : _pick,
                        icon: const Icon(Icons.image_outlined, color: Colors.white70, size: 18),
                        label: const Text('换一张', style: TextStyle(color: Colors.white70)),
                      ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _busy ? null : _publish,
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 12),
                        ),
                        child: Text(_busy ? _hint : '发到故事'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
