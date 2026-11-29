import 'package:flutter/material.dart';

import '../main.dart';
import '../models/album.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 投稿专辑数据：名称、年份、类型、封面、简介、曲目
class ComposeAlbumPage extends StatefulWidget {
  const ComposeAlbumPage({super.key});

  @override
  State<ComposeAlbumPage> createState() => _ComposeAlbumPageState();
}

class _ComposeAlbumPageState extends State<ComposeAlbumPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _titleZhController = TextEditingController();
  final _yearController = TextEditingController(text: '2026');
  final _introController = TextEditingController();
  final _tracksController = TextEditingController();
  final _authorController = TextEditingController();
  AlbumType _type = AlbumType.original;
  String _coverPath = '';
  bool _busy = false;

  @override
  void dispose() {
    _titleController.dispose();
    _titleZhController.dispose();
    _yearController.dispose();
    _introController.dispose();
    _tracksController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final path = await NativeBridge.pickImage();
    if (path == null || !mounted) return;
    setState(() => _coverPath = path);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final provider = ListenableProvider.of(context);
    final tracks = _tracksController.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    await provider.userAlbums.addAlbum(
      title: _titleController.text,
      titleZh: _titleZhController.text,
      year: int.tryParse(_yearController.text.trim()) ?? DateTime.now().year,
      type: _type,
      coverPath: _coverPath,
      intro: _introController.text,
      tracks: tracks,
      author: _authorController.text.trim().isEmpty
          ? (provider.auth.currentAccount?.nickname ?? 'Swiftie_13')
          : _authorController.text.trim(),
    );
    await provider.user.addPoints(15, '投稿专辑数据');
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('投稿专辑数据'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _submit,
            child: const Text('发布'),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.paddingPage),
          children: [
            // 封面
            Center(
              child: GestureDetector(
                onTap: _pickCover,
                child: _coverPath.isEmpty
                    ? Container(
                        width: 120,
                        height: 120,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(height: 4),
                            Text('添加封面', style: AppTextStyles.captionStyle(context)),
                          ],
                        ),
                      )
                    : AppImage(
                        path: _coverPath,
                        width: 120,
                        height: 120,
                        radius: AppSpacing.radiusCard,
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            TextFormField(
              controller: _titleController,
              decoration: const InputDecoration(hintText: '专辑名（英文，必填）'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '专辑名不能为空' : null,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _titleZhController,
              decoration: const InputDecoration(hintText: '中文译名（选填）'),
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _yearController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(hintText: '发行年份'),
                    validator: (v) {
                      final y = int.tryParse((v ?? '').trim());
                      if (y == null || y < 2000 || y > 2100) return '填 2000–2100 的年份';
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: AppSpacing.gapSmall),
                Expanded(
                  child: Container(
                    height: 56,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<AlbumType>(
                        value: _type,
                        isExpanded: true,
                        items: const [
                          DropdownMenuItem(
                            value: AlbumType.original,
                            child: Text('原版'),
                          ),
                          DropdownMenuItem(
                            value: AlbumType.taylorVersion,
                            child: Text("Taylor's Version"),
                          ),
                        ],
                        onChanged: (v) => setState(() => _type = v ?? AlbumType.original),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _introController,
              maxLines: 4,
              maxLength: 400,
              decoration: const InputDecoration(
                hintText: '专辑介绍 / 背景故事',
                alignLabelWithHint: true,
              ),
            ),
            TextFormField(
              controller: _tracksController,
              maxLines: 6,
              decoration: const InputDecoration(
                hintText: '曲目列表，一行一首（选填）\n例如：\nAnti-Hero\nLavender Haze',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _authorController,
              decoration: const InputDecoration(hintText: '署名（默认用你的昵称）'),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            Text(
              '投稿内容保存在本机，会出现在首页专辑板块顶部。',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}
