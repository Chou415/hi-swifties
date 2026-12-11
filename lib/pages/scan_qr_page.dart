import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../data/social_api.dart';
import '../main.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../utils/qr_payload.dart';
import '../widgets/app_image.dart';
import 'chat_page.dart';
import 'find_user_page.dart';
import 'my_qr_page.dart';
import 'user_profile_page.dart';

/// 扫一扫：相机扫二维码 / 从相册识别，解析出 Swiftie 号后搜人、加好友、私信。
class ScanQrPage extends StatefulWidget {
  const ScanQrPage({super.key});

  @override
  State<ScanQrPage> createState() => _ScanQrPageState();
}

class _ScanQrPageState extends State<ScanQrPage> {
  late MobileScannerController _controller;
  int _camKey = 0;
  bool _busy = false;
  String _mySid = '';
  String _myNickname = '';
  String _myAvatar = '';
  bool _myCreator = false;

  @override
  void initState() {
    super.initState();
    _controller = _makeController();
    _loadMySid();
  }

  MobileScannerController _makeController() => MobileScannerController(
        formats: const [BarcodeFormat.qrCode],
        detectionSpeed: DetectionSpeed.noDuplicates,
      );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadMySid() async {
    if ((ApiClient.instance.token ?? '').isEmpty) return;
    try {
      final data = await ApiClient.instance.get('/auth/me');
      final user = data is Map ? data['user'] : null;
      if (user is Map) {
        final sid = user['sid']?.toString() ?? '';
        final nick = user['nickname']?.toString() ?? '';
        final avatar = user['avatar']?.toString() ?? '';
        final creator = user['creator'] == true;
        if (mounted) {
          setState(() {
            _mySid = sid;
            _myNickname = nick;
            _myAvatar = avatar;
            _myCreator = creator;
          });
        }
      }
    } catch (_) {
      // 拿不到自己的号不影响扫码加别人
    }
  }

  void _retryCamera() {
    _controller.dispose();
    setState(() {
      _controller = _makeController();
      _camKey++;
    });
  }

  void _onDetect(BarcodeCapture capture) {
    if (_busy) return;
    final raw =
        capture.barcodes.isNotEmpty ? capture.barcodes.first.rawValue : null;
    if (raw == null || raw.isEmpty) return;
    _process(raw);
  }

  /// 统一处理一段扫码文本：解析 → 搜人 → 弹加好友面板。
  Future<void> _process(String raw) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final sid = QrPayload.parse(raw);
      if (sid == null) {
        await _showUnrecognized(raw);
        return;
      }
      if (_mySid.isEmpty) await _loadMySid();
      if (sid == _mySid) {
        await _showSelf();
        return;
      }
      final list = await SocialApi.searchUsers(sid);
      UserCard? exact;
      for (final u in list) {
        if (u.sid.trim() == sid) {
          exact = u;
          break;
        }
      }
      if (exact == null) {
        await _showNotFound(sid);
        return;
      }
      await _showUserSheet(exact);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '识别失败：${e is ApiException ? e.message : '网络异常，请重试'}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickFromAlbum() async {
    final path = await NativeBridge.pickImage();
    if (path == null || path.isEmpty) return; // 用户取消
    setState(() => _busy = true);
    try {
      final cap = await _controller.analyzeImage(
        path,
        formats: const [BarcodeFormat.qrCode],
      );
      final raw =
          cap != null && cap.barcodes.isNotEmpty ? cap.barcodes.first.rawValue : null;
      if (raw == null || raw.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('没在这张图里识别到二维码')),
          );
        }
        return;
      }
      await _process(raw);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('图片识别失败，换一张试试')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _manualInput() async {
    final ctrl = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('输入 Swiftie 号'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            hintText: '例如 55066267',
            prefixIcon: Icon(Icons.tag),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('查找'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (value != null && value.isNotEmpty) _process(value);
  }

  Future<void> _showUnrecognized(String raw) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('无法识别的二维码'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('这张码里没有可识别的 Swiftie 号：',
                style: TextStyle(fontSize: 12.5, color: AppColors.textHint)),
            const SizedBox(height: 8),
            Container(
              width: double.maxFinite,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF6F0F1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: SelectableText(
                raw,
                maxLines: 4,
                style: const TextStyle(fontSize: 11.5, height: 1.5),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('继续扫码'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _manualInput();
            },
            child: const Text('手动输入'),
          ),
        ],
      ),
    );
  }

  Future<void> _showSelf() async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('这是你自己的二维码'),
        content: const Text('不用扫自己哦，把你的二维码分享给好友，让他们扫码加你吧。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('继续扫码'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MyQrPage(
                    sid: _mySid,
                    nickname: _myNickname,
                    avatar: _myAvatar,
                    creator: _myCreator,
                  ),
                ),
              );
            },
            child: const Text('查看我的二维码'),
          ),
        ],
      ),
    );
  }

  Future<void> _showNotFound(String sid) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('没有找到这个 Swiftie'),
        content: Text('没有找到 Swiftie 号为 $sid 的用户，核对一下号码，或用昵称搜索。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('继续扫码'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const FindUserPage()),
              );
            },
            child: const Text('去手动搜索'),
          ),
        ],
      ),
    );
  }

  Future<void> _showUserSheet(UserCard u) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheet) {
            bool following = u.following;
            bool busy = false;
            Future<void> toggle() async {
              if (busy) return;
              setSheet(() => busy = true);
              final now = await ListenableProvider.of(context).follow.toggle(
                    authorId: u.id,
                    authorName: u.nickname,
                  );
              if (!ctx.mounted) return;
              setSheet(() {
                busy = false;
                following = now;
              });
            }

            return Container(
              margin: const EdgeInsets.all(12),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              decoration: BoxDecoration(
                color: AppColors.card(context),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE6DADA),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      ClipOval(
                        child: u.avatar.isEmpty
                            ? Container(
                                width: 64,
                                height: 64,
                                color: AppColors.primaryLight,
                                child: const Icon(Icons.person,
                                    size: 32, color: AppColors.primary),
                              )
                            : AppImage(path: u.avatar, width: 64, height: 64),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    u.nickname,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                                if (u.creator) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.verified,
                                      size: 15, color: Color(0xFFF2B01E)),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Swiftie 号 ${u.sid} · ${u.followers} 粉丝',
                              style: const TextStyle(
                                  fontSize: 12, color: AppColors.textHint),
                            ),
                            if (u.bio.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                u.bio,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    height: 1.4,
                                    color: AppColors.textSecondary),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (u.isSelf)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Text('这是你自己',
                          style: TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600)),
                    )
                  else ...[
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: FilledButton.icon(
                        onPressed: busy ? null : toggle,
                        style: FilledButton.styleFrom(
                          backgroundColor: following
                              ? AppColors.primaryLight
                              : AppColors.primary,
                          foregroundColor:
                              following ? AppColors.primary : Colors.white,
                          shape: const StadiumBorder(),
                        ),
                        icon: busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.primary),
                              )
                            : Icon(
                                following
                                    ? Icons.check_rounded
                                    : Icons.person_add_alt_1_rounded,
                                size: 18,
                              ),
                        label: Text(
                          following ? '已加好友' : '加好友',
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => UserProfilePage(
                                    authorId: u.id,
                                    authorName: u.nickname,
                                    avatar: u.avatar,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.person_outline, size: 17),
                            label: const Text('查看主页'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(
                                  color: AppColors.primarySoft),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(22)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => ChatPage(
                                    peerId: u.id,
                                    peerName: u.nickname,
                                    peerAvatar: u.avatar,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(Icons.chat_bubble_outline,
                                size: 17),
                            label: const Text('私信'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(
                                  color: AppColors.primarySoft),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(22)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            key: ValueKey(_camKey),
            controller: _controller,
            onDetect: _onDetect,
            errorBuilder: (ctx, err) => _errorView(err),
          ),
          // 顶部栏
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  const Text(
                    '扫一扫',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: '相册',
                    icon: const Icon(Icons.image_outlined,
                        color: Colors.white),
                    onPressed: _pickFromAlbum,
                  ),
                ],
              ),
            ),
          ),
          // 扫描框
          Center(child: _scanFrame()),
          // 底部操作
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '将二维码放入框内，即可自动扫描',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _bottomAction(Icons.image_outlined, '相册', _pickFromAlbum),
                      _bottomAction(Icons.qr_code_2, '我的二维码', () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => MyQrPage(
                              sid: _mySid,
                              nickname: _myNickname,
                              avatar: _myAvatar,
                              creator: _myCreator,
                            ),
                          ),
                        );
                      }),
                      _bottomAction(Icons.edit_outlined, '输入号码', _manualInput),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),
          if (_busy)
            Container(
              color: Colors.black54,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 12),
                    Text('正在识别…',
                        style: TextStyle(color: Colors.white, fontSize: 13)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _scanFrame() {
    const size = 240.0;
    const cornerSize = 26.0;
    const w = 3.0;
    Widget corner(Alignment alignment, BorderRadius radius) {
      return Align(
        alignment: alignment,
        child: SizedBox(
          width: cornerSize,
          height: cornerSize,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                top: alignment.y < 0
                    ? const BorderSide(color: AppColors.primary, width: w)
                    : BorderSide.none,
                bottom: alignment.y > 0
                    ? const BorderSide(color: AppColors.primary, width: w)
                    : BorderSide.none,
                left: alignment.x < 0
                    ? const BorderSide(color: AppColors.primary, width: w)
                    : BorderSide.none,
                right: alignment.x > 0
                    ? const BorderSide(color: AppColors.primary, width: w)
                    : BorderSide.none,
              ),
              borderRadius: radius,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white24, width: 1),
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
          corner(Alignment.topLeft,
              const BorderRadius.only(topLeft: Radius.circular(18))),
          corner(Alignment.topRight,
              const BorderRadius.only(topRight: Radius.circular(18))),
          corner(Alignment.bottomLeft,
              const BorderRadius.only(bottomLeft: Radius.circular(18))),
          corner(Alignment.bottomRight,
              const BorderRadius.only(bottomRight: Radius.circular(18))),
        ],
      ),
    );
  }

  Widget _bottomAction(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white24),
            ),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 6),
          Text(label,
              style: const TextStyle(color: Colors.white, fontSize: 11.5)),
        ],
      ),
    );
  }

  Widget _errorView(MobileScannerException err) {
    final denied =
        err.errorCode == MobileScannerErrorCode.permissionDenied;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined,
                size: 56, color: Colors.white54),
            const SizedBox(height: 14),
            const Text(
              '相机不可用',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              denied
                  ? '需要相机权限才能扫码，请在系统设置中允许 Hi, Swifties 使用相机；也可以直接从相册识别二维码。'
                  : '相机启动失败，可以从相册选择二维码图片识别。',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  color: Colors.white70, fontSize: 12.5, height: 1.6),
            ),
            const SizedBox(height: 18),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 12,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: _retryCamera,
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('重试'),
                ),
                OutlinedButton.icon(
                  onPressed: _pickFromAlbum,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                  ),
                  icon: const Icon(Icons.image_outlined, size: 18),
                  label: const Text('从相册选择'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
