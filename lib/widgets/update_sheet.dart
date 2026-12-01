import 'package:flutter/material.dart';

import '../services/app_update.dart';
import 'ui_kit.dart';

/// 应用内更新的弹窗：展示版本说明 → 下载进度 → 调起安装。
///
/// 用 [show] 打开，关闭返回 true 表示已经发起安装。
class UpdateSheet extends StatefulWidget {
  const UpdateSheet({super.key, required this.release, this.manual = false});

  final AppRelease release;

  /// 用户自己点「检查更新」进来的：即使已是最新也要给反馈
  final bool manual;

  static Future<bool?> show(BuildContext context, AppRelease release, {bool manual = false}) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: !release.force,
      builder: (_) => UpdateSheet(release: release, manual: manual),
    );
  }

  @override
  State<UpdateSheet> createState() => _UpdateSheetState();
}

class _UpdateSheetState extends State<UpdateSheet> {
  double _progress = 0;
  bool _downloading = false;
  bool _installing = false;
  String? _error;

  String? _apkPath;

  Future<void> _startDownload() async {
    if (_downloading) return;
    // 已经下好了（比如刚去授过权限）就直接装，不重复下载
    final ready = _apkPath;
    if (ready != null) {
      await _installWith(ready);
      return;
    }

    setState(() {
      _downloading = true;
      _error = null;
      _progress = 0;
    });

    final service = AppUpdateService.instance;
    try {
      final path = await service.download(
        widget.release,
        onProgress: (p) {
          if (!mounted) return;
          setState(() => _progress = p < 0 ? 0 : p);
        },
      );
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _apkPath = path;
      });
      await _installWith(path);
    } on AppUpdateException catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = '下载出错了：$e';
      });
    }
  }

  Future<void> _installWith(String path) async {
    final service = AppUpdateService.instance;
    setState(() {
      _installing = true;
      _error = null;
    });
    final allowed = await service.canInstall();
    if (!allowed) {
      await service.openInstallSettings();
      if (!mounted) return;
      setState(() {
        _installing = false;
        _error = '已跳到「安装未知应用」，允许 Hi, Swifties 后回来点“继续安装”';
      });
      return;
    }
    final ok = await service.install(path);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _installing = false;
        _error = '没能调起安装器，再点一次“继续安装”试试';
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final rel = widget.release;
    final busy = _downloading || _installing;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFFF2635F), Color(0xFFFF8A6A), Color(0xFFF58FB0)],
                    ),
                  ),
                  child: const Icon(Icons.system_update_alt_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '发现新版本',
                        style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: Color(0xFF3D3033)),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'v${rel.version}${rel.sizeText.isEmpty ? '' : ' · ${rel.sizeText}'}',
                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF9A8A8D)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (rel.notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFDF3F3),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final n in rel.notes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '· $n',
                          style: const TextStyle(fontSize: 12.8, height: 1.55, color: Color(0xFF6B5B5E)),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (busy) ...[
              const SizedBox(height: 18),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: _downloading && _progress > 0 ? _progress : null,
                  minHeight: 6,
                  backgroundColor: const Color(0xFFF3E3E3),
                  valueColor: const AlwaysStoppedAnimation(Color(0xFFF2635F)),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _downloading
                    ? (_progress > 0 ? '正在下载 ${(_progress * 100).toStringAsFixed(0)}%' : '正在下载…')
                    : '正在打开安装器…',
                style: const TextStyle(fontSize: 12, color: Color(0xFF9A8A8D)),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(
                _error!,
                style: const TextStyle(fontSize: 12.5, height: 1.5, color: Color(0xFFD05353)),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                if (!rel.force)
                  Expanded(
                    child: GestureDetector(
                      onTap: busy ? null : () => Navigator.of(context).pop(false),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(vertical: 11),
                        child: Text(
                          '稍后再说',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 13.5, color: Color(0xFF9A8A8D)),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Opacity(
                    opacity: busy ? 0.6 : 1,
                    child: GradientPillButton(
                      label: _installing
                          ? '正在打开…'
                          : (_apkPath != null
                              ? '继续安装'
                              : (_error == null ? '立即更新' : '重试')),
                      icon: Icons.download_rounded,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      onTap: busy ? null : _startDownload,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              '安装包由本应用直接下载，覆盖安装不会丢数据',
              style: TextStyle(fontSize: 11, color: Color(0xFFB7A9AC)),
            ),
          ],
        ),
      ),
    );
  }
}
