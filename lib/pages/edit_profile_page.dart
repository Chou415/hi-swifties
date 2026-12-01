import 'package:flutter/material.dart';

import '../data/image_upload.dart';
import '../main.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 编辑个人资料：头像、昵称、简介
class EditProfilePage extends StatefulWidget {
  final String initialNickname;
  final String initialBio;
  final String initialAvatar;
  final String? email;

  const EditProfilePage({
    super.key,
    required this.initialNickname,
    required this.initialBio,
    required this.initialAvatar,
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
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _nicknameController = TextEditingController(text: widget.initialNickname);
    _bioController = TextEditingController(text: widget.initialBio);
    _avatarPath = widget.initialAvatar;
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    final path = await NativeBridge.pickImage();
    if (path == null || !mounted) return;
    setState(() => _avatarPath = path);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final provider = ListenableProvider.of(context);

    // 头像先上传，本机路径换成网络地址（未接后端时保持原路径）
    final picked = _avatarPath;
    String avatar = picked;
    final needUpload = picked.isNotEmpty &&
        !picked.startsWith('http') &&
        !picked.startsWith('assets/');
    if (needUpload) {
      final uploaded = await ImageUploadService.upload(picked);
      if (uploaded == null && ImageUploadService.canUpload) {
        // 上传失败还往下走，服务器只认 http 地址，头像就会变成空白
        if (!mounted) return;
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('头像没传上去，检查下网络再点保存')),
        );
        return;
      }
      avatar = uploaded ?? picked;
    }

    await provider.user.saveProfile(
      nickname: _nicknameController.text,
      bio: _bioController.text,
      avatarPath: avatar,
    );
    await provider.auth.updateRemoteProfile(
      nickname: _nicknameController.text.trim(),
      bio: _bioController.text.trim(),
      avatar: avatar.isEmpty || !avatar.startsWith('http') ? null : avatar,
    );

    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('资料已保存')),
    );
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('编辑资料'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _save,
            child: const Text('保存'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.paddingPage),
          children: [
            Center(
              child: GestureDetector(
                onTap: _pickAvatar,
                child: Column(
                  children: [
                    ClipOval(
                      child: _avatarPath.isEmpty
                          ? Container(
                              width: 88,
                              height: 88,
                              color: Theme.of(context).colorScheme.primaryContainer,
                              child: Icon(
                                Icons.person,
                                size: 44,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            )
                          : AppImage(
                              path: _avatarPath,
                              width: 88,
                              height: 88,
                            ),
                    ),
                    const SizedBox(height: 8),
                    Text('点击更换头像', style: AppTextStyles.captionStyle(context)),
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
