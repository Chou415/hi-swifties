import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../data/image_upload.dart';
import '../main.dart';
import '../models/news_item.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 发布资讯：用户自定义上传标题、摘要、正文与封面
class ComposeNewsPage extends StatefulWidget {
  const ComposeNewsPage({super.key});

  @override
  State<ComposeNewsPage> createState() => _ComposeNewsPageState();
}

class _ComposeNewsPageState extends State<ComposeNewsPage> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _summaryController = TextEditingController();
  final _contentController = TextEditingController();
  final _authorController = TextEditingController();

  NewsCategory _category = NewsCategory.newAlbum;
  String _coverPath = '';
  bool _busy = false;
  String? _uploadHint;

  @override
  void dispose() {
    _titleController.dispose();
    _summaryController.dispose();
    _contentController.dispose();
    _authorController.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final path = await NativeBridge.pickImage();
    if (path == null) return;
    if (!mounted) return;
    setState(() => _coverPath = path);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _uploadHint = _coverPath.isEmpty ? '发布中…' : '上传封面…';
    });
    final provider = ListenableProvider.of(context);
    final news = provider.news;

    // 封面先上传，换成可跨设备访问的地址（未接后端时保留本地路径）
    String cover = '';
    if (_coverPath.isNotEmpty) {
      final uploaded = await ImageUploadService.upload(_coverPath);
      if (uploaded == null && ImageUploadService.canUpload) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _uploadHint = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('封面上传失败：${ImageUploadService.lastError ?? '未知原因'}'),
        ));
        return;
      }
      cover = uploaded ?? _coverPath;
    }
    if (!mounted) return;
    if (_coverPath.isNotEmpty) setState(() => _uploadHint = '发布中…');

    final rawAuthor = _authorController.text.trim();
    final author = rawAuthor.isNotEmpty
        ? rawAuthor
        : (provider.auth.remoteUser?.nickname ?? '');

    try {
      await news.addNews(
        title: _titleController.text.trim(),
        summary: _summaryController.text.trim(),
        content: _contentController.text.trim(),
        category: _category,
        coverPath: cover,
        author: author,
      );
      await provider.user.addPoints(20, '发布资讯');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _uploadHint = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('发布失败：${e.message}')),
      );
      return;
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('发布资讯'),
        actions: [
          TextButton(
            onPressed: _busy ? null : _submit,
            child: Text(_busy ? (_uploadHint ?? '发布中…') : '发布'),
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
            // 封面上传
            GestureDetector(
              onTap: _pickCover,
              child: Container(
                height: 160,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                ),
                clipBehavior: Clip.antiAlias,
                child: _coverPath.isEmpty
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.add_photo_alternate_outlined,
                            size: 34,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 6),
                          Text('上传封面图', style: AppTextStyles.captionStyle(context)),
                        ],
                      )
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          AppImage(path: _coverPath, fit: BoxFit.cover),
                          Positioned(
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                              ),
                              child: const Text(
                                '点击更换',
                                style: TextStyle(color: Colors.white, fontSize: 11),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            // 分类
            Wrap(
              spacing: AppSpacing.gapSmall,
              children: NewsCategory.values.map((c) {
                final active = c == _category;
                return ChoiceChip(
                  label: Text(c.label),
                  selected: active,
                  onSelected: (_) => setState(() => _category = c),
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
              decoration: const InputDecoration(hintText: '资讯标题'),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '标题不能为空' : null,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _summaryController,
              maxLines: 2,
              decoration: const InputDecoration(hintText: '一句话摘要（选填）'),
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _contentController,
              minLines: 6,
              maxLines: 12,
              decoration: const InputDecoration(
                hintText: '正文内容，可分段落填写',
                alignLabelWithHint: true,
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '正文不能为空' : null,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _authorController,
              decoration: const InputDecoration(hintText: '署名（选填，默认本机用户）'),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            Text(
              '自定义资讯保存在本机，可在资讯页查看，长按可删除。',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}
