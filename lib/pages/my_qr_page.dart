import 'dart:convert';
import 'dart:ui' as ui show ImageByteFormat;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:qr_flutter/qr_flutter.dart';

import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../utils/qr_payload.dart';
import '../widgets/app_image.dart';
import 'auth_page.dart';
import 'scan_qr_page.dart';

/// 我的二维码：头像 / 昵称 / Swiftie 号 + 二维码，
/// 支持保存到相册、系统分享、复制号码，好友扫码即可加好友。
class MyQrPage extends StatefulWidget {
  const MyQrPage({
    super.key,
    required this.sid,
    required this.nickname,
    this.avatar = '',
    this.creator = false,
  });

  final String sid;
  final String nickname;
  final String avatar;
  final bool creator;

  @override
  State<MyQrPage> createState() => _MyQrPageState();
}

class _MyQrPageState extends State<MyQrPage> {
  final GlobalKey _cardKey = GlobalKey();
  bool _busy = false;

  bool get _hasSid => widget.sid.trim().isNotEmpty;

  Future<String?> _renderPngBase64() async {
    final obj = _cardKey.currentContext?.findRenderObject();
    if (obj is! RenderRepaintBoundary) return null;
    final image = await obj.toImage(pixelRatio: 3.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return null;
    return base64Encode(bytes.buffer.asUint8List());
  }

  Future<void> _save() async {
    if (_busy || !_hasSid) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final b64 = await _renderPngBase64();
      if (b64 == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('二维码生成失败，请重试')),
        );
        return;
      }
      final saved = await NativeBridge.saveToGallery(base64: b64);
      messenger.showSnackBar(SnackBar(
        content: Text(saved != null
            ? '已保存到相册（Pictures/HiSwifties）'
            : '保存失败，请重试'),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _share() async {
    if (_busy || !_hasSid) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final b64 = await _renderPngBase64();
      if (b64 == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('二维码生成失败，请重试')),
        );
        return;
      }
      final path = await NativeBridge.saveImage(b64);
      if (path == null) {
        await NativeBridge.saveToGallery(base64: b64);
        messenger.showSnackBar(
          const SnackBar(content: Text('已保存到相册，可从相册分享给好友')),
        );
        return;
      }
      final ok = await NativeBridge.shareImage(path: path);
      if (!ok) {
        await NativeBridge.saveToGallery(path: path);
        messenger.showSnackBar(
          const SnackBar(content: Text('已保存到相册，可从相册分享给好友')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copySid() async {
    if (!_hasSid) return;
    await Clipboard.setData(ClipboardData(text: widget.sid));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Swiftie 号已复制'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('我的二维码'),
        actions: [
          IconButton(
            tooltip: '扫一扫',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ScanQrPage()),
            ),
            icon: const Icon(Icons.qr_code_scanner),
          ),
        ],
      ),
      body: !_hasSid
          ? _buildLoggedOut()
          : ListView(
              padding: const EdgeInsets.fromLTRB(24, 18, 24, 36),
              children: [
                Center(child: _buildCard()),
                const SizedBox(height: 22),
                _buildPrimaryButton(),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildOutlineButton(
                          Icons.ios_share_rounded, '分享二维码', _share),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildOutlineButton(
                          Icons.copy_rounded, '复制 Swiftie 号', _copySid),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                const Text(
                  '好友用 Hi, Swifties 扫一扫，或用微信 / 系统相机扫码，\n即可找到你并加为 Swiftie 好友',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.6,
                    color: AppColors.textHint,
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildCard() {
    return RepaintBoundary(
      key: _cardKey,
      child: Container(
        width: 300,
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22E5636E),
              blurRadius: 26,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLight,
                    shape: BoxShape.circle,
                  ),
                  child: ClipOval(
                    child: widget.avatar.isEmpty
                        ? Container(
                            width: 54,
                            height: 54,
                            color: AppColors.primaryLight,
                            child: const Icon(Icons.person,
                                color: AppColors.primary, size: 28),
                          )
                        : AppImage(path: widget.avatar, width: 54, height: 54),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              widget.nickname,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (widget.creator) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.verified,
                                size: 15, color: Color(0xFFF2B01E)),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Swiftie 号 ${widget.sid}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textHint,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.primarySoft.withValues(alpha: 0.5),
                  width: 1,
                ),
              ),
              child: QrImageView(
                data: QrPayload.build(widget.sid),
                version: QrVersions.auto,
                size: 216,
                backgroundColor: Colors.white,
                eyeStyle: const QrEyeStyle(color: Color(0xFF2B2128)),
                dataModuleStyle:
                    const QrDataModuleStyle(color: Color(0xFF2B2128)),
              ),
            ),
            const SizedBox(height: 14),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.favorite, size: 13, color: AppColors.primary),
                SizedBox(width: 6),
                Text(
                  '扫一扫，加我为 Swiftie 好友',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Hi, Swifties',
              style: TextStyle(
                fontSize: 10.5,
                letterSpacing: 2,
                color: AppColors.textHint,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrimaryButton() {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton.icon(
        onPressed: _busy ? null : _save,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.download_rounded, size: 19),
        label: Text(
          _busy ? '正在生成…' : '保存到相册',
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _buildOutlineButton(
      IconData icon, String label, VoidCallback onTap) {
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        onPressed: _busy ? null : onTap,
        icon: Icon(icon, size: 17),
        label: Text(
          label,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primarySoft),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      ),
    );
  }

  Widget _buildLoggedOut() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_2, size: 64, color: AppColors.primarySoft),
            const SizedBox(height: 14),
            const Text(
              '登录后生成专属二维码',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              '每个 Swiftie 都有一个专属 Swiftie 号，\n登录后即可生成二维码分享给好友',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.6, color: AppColors.textHint),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AuthPage()),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(22),
                ),
              ),
              child: const Text('去登录'),
            ),
          ],
        ),
      ),
    );
  }
}
