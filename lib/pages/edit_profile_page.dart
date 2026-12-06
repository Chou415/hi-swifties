import 'package:flutter/material.dart';

import '../data/image_upload.dart';
import '../main.dart';
import '../services/image_prep.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 编辑个人资料：头像、昵称、简介
class EditProfilePage extends StatefulWidget {
  final String initialNickname;
  final String initialBio;
  final String initialAvatar;
  /// 主页封面：http 地址，空串表示默认渐变
  final String initialCover;
  final String? email;

  const EditProfilePage({
    super.key,
    required this.initialNickname,
    required this.initialBio,
    required this.initialAvatar,
    this.initialCover = '',
    this.email,
  });

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nicknameController;
  late final TextEditingController _bioController;
  late String _avatarPath;
  late String _coverPath;
  bool _busy = false;
  bool _picking = false;
  bool _pickingCover = false;
  PreparedImage? _pendingCover;
  /// 刚选好、还没上传的头像（规整过，上传时直接用，避免重复解码）
  PreparedImage? _pending;
  /// 头像是「只存在本机」时给用户一句实话
  String _localHint = '';

  @override
  void initState() {
    super.initState();
    _nicknameController = TextEditingController(text: widget.initialNickname);
    _bioController = TextEditingController(text: widget.initialBio);
    _avatarPath = widget.initialAvatar;
    _coverPath = widget.initialCover;
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    if (_picking || _busy) return;
    setState(() => _picking = true);

    final r = await NativeBridge.pickImageResult();
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _picking = false);
      // 取消不打扰用户，其余都说明原因
      if (r.error != null && !r.error!.startsWith('已取消')) _toast(r.error!);
      return;
    }

    final picked = r.path!;
    // 立刻上屏，别等转码；转码失败也只是退回原图
    setState(() {
      _avatarPath = picked;
      _pending = null;
      _localHint = '';
    });

    final prepared = await prepareImageForUpload(picked);
    if (!mounted) return;

    // 选好的图存进应用目录，别留在系统临时目录里被清掉
    var display = prepared?.path ?? picked;
    final saved = await NativeBridge.saveLocalImage(display);
    if (saved != null && saved.isNotEmpty) display = saved;

    if (!mounted) return;
    setState(() {
      _pending = prepared;
      _avatarPath = display;
      _picking = false;
    });
  }

  Future<void> _pickCover() async {
    if (_pickingCover || _busy) return;
    setState(() => _pickingCover = true);
    final r = await NativeBridge.pickImageResult();
    if (!mounted) return;
    if (!r.ok) {
      setState(() => _pickingCover = false);
      if (r.error != null && !r.error!.startsWith('已取消')) _toast(r.error!);
      return;
    }
    final picked = r.path!;
    setState(() {
      _coverPath = picked;
      _pendingCover = null;
      _pickingCover = false;
    });
    final prepared = await prepareImageForUpload(picked);
    if (!mounted || prepared == null) return;
    final saved = await NativeBridge.saveLocalImage(prepared.path ?? picked);
    if (!mounted) return;
    setState(() {
      _pendingCover = prepared;
      if (saved != null && saved.isNotEmpty) _coverPath = saved;
    });
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 3),
      ));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_busy) return;
    setState(() => _busy = true);
    final provider = ListenableProvider.of(context);

    // 头像先上传，本机路径换成网络地址（未接后端时保持原路径）
    final picked = _avatarPath;
    String avatar = picked;
    final needUpload = picked.isNotEmpty &&
        !picked.startsWith('http') &&
        !picked.startsWith('assets/');
    if (needUpload) {
      if (!ImageUploadService.canUpload) {
        // 没有后端或未登录：只能存本机，必须说清楚，否则换设备就「头像没了」
        avatar = picked;
        _localHint = '当前未登录或没连服务器，头像只存在这台手机，换设备看不到。';
      } else {
        final prepared = _pending ??
            await prepareImageForUpload(picked);
        final uploaded = prepared == null
            ? await ImageUploadService.upload(picked)
            : await ImageUploadService.uploadBytes(prepared.bytes, mime: prepared.mime);
        if (uploaded == null) {
          if (!mounted) return;
          setState(() => _busy = false);
          _toast('头像没传上去：${ImageUploadService.lastError ?? '未知原因'}');
          return;
        }
        avatar = uploaded;
        _localHint = '';
      }
    }

    // 封面同理：本机图先传成网络地址，失败就拦下并提示
    final coverPicked = _coverPath;
    var cover = coverPicked;
    final needCoverUpload = coverPicked.isNotEmpty &&
        !coverPicked.startsWith('http') &&
        !coverPicked.startsWith('assets/');
    if (needCoverUpload) {
      if (!ImageUploadService.canUpload) {
        cover = coverPicked;
      } else {
        final prepared = _pendingCover ?? await prepareImageForUpload(coverPicked);
        final uploaded = prepared == null
            ? await ImageUploadService.upload(coverPicked)
            : await ImageUploadService.uploadBytes(prepared.bytes, mime: prepared.mime);
        if (uploaded == null) {
          if (!mounted) return;
          setState(() => _busy = false);
          _toast('封面没传上去：${ImageUploadService.lastError ?? '未知原因'}');
          return;
        }
        cover = uploaded;
      }
    }

    await provider.user.saveProfile(
      nickname: _nicknameController.text,
      bio: _bioController.text,
      avatarPath: avatar,
      coverPath: cover,
    );
    final synced = await provider.auth.updateRemoteProfile(
      nickname: _nicknameController.text.trim(),
      bio: _bioController.text.trim(),
      avatar: avatar.isEmpty || !avatar.startsWith('http') ? null : avatar,
      cover: cover.startsWith('http') ? cover : (cover.isEmpty ? '' : null),
    );

    if (!mounted) return;
    setState(() => _busy = false);
    final remoteAvatar = avatar.startsWith('http');
    _toast(remoteAvatar && !synced
        ? '图片传上去了，但账号资料没同步成功，重新登录后再保存一次'
        : '资料已保存');
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('编辑资料'),
        actions: [
          if (_busy)
            const Padding(
              padding: EdgeInsets.only(right: 20),
              child: Center(
                child: SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            TextButton(
              onPressed: _save,
              child: const Text('保存'),
            ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.paddingPage),
          children: [
            // 主页封面：整块可点，换一张图
            GestureDetector(
              onTap: _pickCover,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 118,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_coverPath.isEmpty)
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [AppColors.primary, AppColors.primarySoft, AppColors.accentPurple],
                            ),
                          ),
                        )
                      else
                        AppImage(path: _coverPath, fit: BoxFit.cover),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x33000000), Color(0x66000000)],
                          ),
                        ),
                      ),
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_pickingCover)
                                const SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              else
                                const Icon(Icons.photo_camera_outlined, size: 15, color: Colors.white),
                              const SizedBox(width: 5),
                              Text(
                                _coverPath.isEmpty ? '设置主页封面' : '更换主页封面',
                                style: const TextStyle(fontSize: 12, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: GestureDetector(
                onTap: _pickAvatar,
                child: Column(
                  children: [
                    ClipOval(
                      child: SizedBox(
                        width: 88,
                        height: 88,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (_avatarPath.isEmpty)
                              Container(
                                color: Theme.of(context).colorScheme.primaryContainer,
                                child: Icon(
                                  Icons.person,
                                  size: 44,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              )
                            else
                              AppImage(
                                path: _avatarPath,
                                width: 88,
                                height: 88,
                              ),
                            if (_picking)
                              Container(
                                color: Colors.black.withValues(alpha: 0.45),
                                child: const Center(
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('点击更换头像', style: AppTextStyles.captionStyle(context)),
                    if (_localHint.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 32),
                        child: Text(
                          _localHint,
                          textAlign: TextAlign.center,
                          style: AppTextStyles.captionStyle(context),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            TextFormField(
              controller: _nicknameController,
              maxLength: 16,
              decoration: const InputDecoration(hintText: '昵称'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '昵称不能为空' : null,
            ),
            TextFormField(
              controller: _bioController,
              maxLines: 3,
              maxLength: 60,
              decoration: const InputDecoration(
                hintText: '一句话介绍自己，例如「13 年老粉，偏爱 folklore」',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            if (widget.email != null)
              Container(
                padding: const EdgeInsets.all(AppSpacing.paddingCard),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.mail_outline, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.email!,
                        style: AppTextStyles.bodyStyle(context),
                      ),
                    ),
                    Text('账号邮箱不可修改', style: AppTextStyles.captionStyle(context)),
                  ],
                ),
              ),
            const SizedBox(height: AppSpacing.gapMedium),
            Text(
              ListenableProvider.of(context).auth.usingBackend
                  ? '资料已同步到服务器，换设备登录也能看到。'
                  : '资料保存在本机，接入后端后会同步到账号。',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}
