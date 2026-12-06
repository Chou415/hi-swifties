import 'dart:async';

import 'package:flutter/material.dart';

import '../services/app_update.dart';
import 'update_sheet.dart';

/// 挂在 MaterialApp 里面：启动几秒后安静地查一次版本，
/// 有新包才弹更新弹窗；没网、没后端、已是最新都什么都不做。
class UpdateWatcher extends StatefulWidget {
  const UpdateWatcher({super.key, required this.child});

  final Widget child;

  @override
  State<UpdateWatcher> createState() => _UpdateWatcherState();
}

class _UpdateWatcherState extends State<UpdateWatcher> {
  Timer? _timer;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    if (!AppUpdateService.instance.supported) return;
    // 等首屏和登录态都稳下来再查，避免和启动动画抢焦点
    _timer = Timer(const Duration(seconds: 4), _check);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _check() async {
    if (_shown || !mounted) return;
    final service = AppUpdateService.instance;
    final rel = await service.check();
    if (!mounted || rel == null || !service.isNewer(rel)) return;
    _shown = true;
    // 先悄悄把安装包下好，弹窗里用户直接就能点安装
    service.prefetch(rel).ignore();
    await UpdateSheet.show(context, rel);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
