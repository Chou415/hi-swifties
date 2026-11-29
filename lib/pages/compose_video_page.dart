import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../main.dart';
import '../models/video_item.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 投稿视频页：外链视频 + 话题标签 + 简介 + 可选封面。
///
/// 视频文件不托管在本机，填写 B站 / YouTube 等外链；
/// 未填链接时，播放时按标题在 B站搜索。
class ComposeVideoPage extends StatefulWidget {
  const ComposeVideoPage({super.key});

  @override
  State<ComposeVideoPage> createState() => _ComposeVideoPageState();
}

class _ComposeVideoPageState extends State<ComposeVideoPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _urlController = TextEditingController();
  final _descController = TextEditingController();
  final _durationController = TextEditingController();

  VideoType _type = VideoType.mv;
  String? _coverPath;
  bool _busy = false;

  @override
  void dispose() {
    _titleController.dispose();
    _urlController.dispose();
    _descController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final path = await NativeBridge.pickImage();
    if (path == null) return;
    if (!mounted) return;
    setState(() => _coverPath = path);
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final provider = ListenableProvider.of(context);
    setState(() => _busy = true);

    // 选了本地封面就复制到应用持久目录，避免重启后临时路径失效。
    String? cover = _coverPath;
    if (cover != null && cover.isNotEmpty) {
      final saved = await NativeBridge.saveLocalImage(cover);
      if (saved != null && saved.isNotEmpty) cover = saved;
    }

    try {
      await provider.videos.addVideo(
        title: _titleController.text,
        type: _type,
        description: _descController.text,
        url: _urlController.text,
        coverAsset: cover ?? '',
        duration: _durationController.text,
        source: '粉丝投稿',
      );
      await provider.user.addPoints(10, '投稿视频');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('投稿失败：${e.message}');
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('投稿视频'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? '发布中…' : '发布'),
          ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(3),
                child: LinearProgressIndicator(minHeight: 3),
              )
            : null,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.paddingPage),
          children: [
            // 封面选择
            GestureDetector(
              onTap: _pickCover,
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    AppImage(
                      path: _coverPath,
                      fit: BoxFit.cover,
                      radius: AppSpacing.radiusCard,
                    ),
                    if (_coverPath == null)
                      Container(
                        decoration: BoxDecoration(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusCard),
                          color: AppColors.primaryLight,
                        ),
                        child: const Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.image_outlined,
                                color: AppColors.primary, size: 32),
                            SizedBox(height: 6),
                            Text('点击选择封面',
                                style: TextStyle(
                                    color: AppColors.primary, fontSize: 13)),
                          ],
                        ),
                      ),
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusButton),
                        ),
                        child: const Text('更换封面',
                            style:
                                TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.gapMedium),

            // 话题分类
            Wrap(
              spacing: AppSpacing.gapSmall,
              runSpacing: AppSpacing.gapSmall,
              children: VideoType.values.map((t) {
                final active = t == _type;
                return ChoiceChip(
                  label: Text(t.topicTag),
                  selected: active,
                  onSelected: (_) => setState(() => _type = t),
                  backgroundColor: Theme.of(context).cardTheme.color,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    color: active
                        ? Theme.of(context).colorScheme.onPrimary
                        : Theme.of(context).colorScheme.onSurface,
                  ),
                  side: BorderSide.none,
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.gapMedium),

            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(
                labelText: '标题',
                hintText: '例如：Cruel Summer 演唱会饭拍',
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '起个标题吧' : null,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _urlController,
              decoration: const InputDecoration(
                labelText: '视频链接（选填）',
                hintText: '粘贴 B站 / YouTube 链接；留空则按标题搜索',
              ),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _durationController,
              decoration: const InputDecoration(
                labelText: '时长（选填）',
                hintText: '例如 3:42',
              ),
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _descController,
              maxLines: 4,
              minLines: 3,
              decoration: const InputDecoration(
                labelText: '简介',
                hintText: '介绍这条视频的看点、出处或背景…',
                alignLabelWithHint: true,
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '写点简介再发布吧' : null,
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            Text(
              '投稿与封面只保存在本机；接入后端后可同步到账号下。视频文件请通过外链分享。',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}
