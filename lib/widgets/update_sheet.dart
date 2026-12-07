import 'package:flutter/material.dart';

import '../services/app_update.dart';
import '../theme/app_colors.dart';
import 'ui_kit.dart';

/// 应用内更新的弹窗：展示版本说明 → 后台下载进度 → 一键调起安装。
///
/// 安装包在 [UpdateWatcher] 发现新版本时就已经开始下载，弹窗只负责展示结果；
/// 用户点开时若已下好，按钮直接是「立即安装」。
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
  bool _installing = false;
  String? _error;
  String? _apkPath;

  AppUpdateService get _service => AppUpdateService.instance;

  @override
  void initState() {
    super.initState();
    // 弹窗一出现就确保下载在跑（若启动时已在下，这里复用的是同一次）
    _ensureDownloaded();
  }

  /// 后台把包下好，但不自动安装——装不装由用户点按钮决定。
  Future<void> _ensureDownloaded() async {
    final ready = _service.prefetchedPath.value;
    if (ready != null) {
      if (mounted) setState(() => _apkPath = ready);
      return;
    }
    try {
      final path = await _service.prefetch(widget.release);
      if (!mounted) return;
      setState(() {
        _apkPath = path;
        _error = null;
      });
    } on AppUpdateException catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '下载出错了：$e');
    }
  }

  Future<void> _install() async {
    final path = _apkPath ?? _service.prefetchedPath.value;
    if (path == null) return;
    setState(() {
      _installing = true;
      _error = null;
    });
    final allowed = await _service.canInstall();
    if (!allowed) {
      await _service.openInstallSettings();
      if (!mounted) return;
      setState(() {
        _installing = false;
        _error = '已跳到「安装未知应用」，允许 Hi, Swifties 后回来点“继续安装”';
      });
      return;
    }
    final ok = await _service.install(path);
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

  Future<void> _retry() async {
    setState(() => _error = null);
    await _ensureDownloaded();
  }

  @override
  Widget build(BuildContext context) {
    final rel = widget.release;
    return Dialog(
      backgroundColor: AppColors.sheet(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 28),
      child: ValueListenableBuilder<double>(
        valueListenable: _service.prefetchProgress,
        builder: (context, progress, _) {
          final ready = _apkPath != null;
          final downloading = !ready && _error == null && !_installing;
          final busy = _installing || downloading;
          return Padding(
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
                            'v${rel.version}${rel.sizeText.isEmpty ? '' : ' · ${rel.sizeText}'}'
                            '   当前 ${AppUpdateService.instance.installedLabel}',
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
                      color: AppColors.card(context),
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
                if (downloading) ...[
                  const SizedBox(height: 18),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress > 0 ? progress : null,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFF3E3E3),
                      valueColor: const AlwaysStoppedAnimation(Color(0xFFF2635F)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<double>(
                    valueListenable: _service.speedBytes,
                    builder: (context, speed, _) {
                      final mbps = speed / (1024 * 1024);
                      final sizeMb = rel.size / (1024 * 1024);
                      var eta = '';
                      if (speed > 0 && rel.size > 0 && progress < 1) {
                        final left = sizeMb * (1 - progress);
                        final sec = left / mbps;
                        eta = sec < 60
                            ? ' · 约 ${sec.toStringAsFixed(0)} 秒'
                            : ' · 约 ${(sec / 60).toStringAsFixed(1)} 分钟';
                      }
                      final base = progress > 0
                          ? '已在后台下载 ${(progress * 100).toStringAsFixed(0)}%'
                          : '已在后台下载';
                      final sp = mbps >= 0.1 ? ' · ${mbps.toStringAsFixed(1)} MB/s$eta' : '';
                      return Text(
                        '$base$sp，下好就能一键安装',
                        style: const TextStyle(fontSize: 12, color: Color(0xFF9A8A8D)),
                      );
                    },
                  ),
                ],
                if (ready && !_installing) ...[
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      const Icon(Icons.check_circle_rounded, size: 15, color: Color(0xFF5FBF8B)),
                      const SizedBox(width: 6),
                      Text(
                        '安装包已下载好，点一下就装',
                        style: TextStyle(fontSize: 12, color: const Color(0xFF5FBF8B).withValues(alpha: 0.95)),
                      ),
                    ],
                  ),
                ],
                if (_installing) ...[
                  const SizedBox(height: 18),
                  const ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(99)),
                    child: LinearProgressIndicator(
                      minHeight: 6,
                      backgroundColor: Color(0xFFF3E3E3),
                      valueColor: AlwaysStoppedAnimation(Color(0xFFF2635F)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text('正在打开安装器…', style: TextStyle(fontSize: 12, color: Color(0xFF9A8A8D))),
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
                          onTap: _installing ? null : () => Navigator.of(context).pop(false),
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
                              : (ready
                                  ? (_error == null ? '立即安装' : '继续安装')
                                  : (_error == null ? '下载中…' : '重试下载')),
                          icon: ready ? Icons.install_mobile_rounded : Icons.download_rounded,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          onTap: busy
                              ? null
                              : (ready ? _install : (_error == null ? null : _retry)),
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
          );
        },
      ),
    );
  }
}
