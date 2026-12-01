import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../data/image_upload.dart';
import '../data/topic_utils.dart';
import '../main.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';

/// 发帖页：话题标签 + # 话题 + 正文 + 配图
class ComposePostPage extends StatefulWidget {
  const ComposePostPage({super.key});

  @override
  State<ComposePostPage> createState() => _ComposePostPageState();
}

class _ComposePostPageState extends State<ComposePostPage> {
  final _contentController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final List<String> _images = [];

  String _tag = '专辑';
  bool _busy = false;
  String? _uploadHint;

  static const List<String> _tags = ['专辑', '巡演', '歌曲'];

  @override
  void dispose() {
    _contentController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_images.length >= 3) {
      _toast('最多选择 3 张图片');
      return;
    }
    final path = await NativeBridge.pickImage();
    if (path == null) return;
    if (!mounted) return;
    setState(() => _images.add(path));
  }

  Future<void> _addTopic(List<TopicStat> hotTopics) async {
    final controller = TextEditingController();
    final topic = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('添加话题'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              decoration: const InputDecoration(hintText: '输入话题名，例如 ErasTour'),
            ),
            if (hotTopics.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('热门话题', style: AppTextStyles.captionStyle(ctx)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: hotTopics
                    .take(6)
                    .map(
                      (t) => ActionChip(
                        label: Text(t.tag, style: const TextStyle(fontSize: 12)),
                        onPressed: () => Navigator.of(ctx).pop(t.topic),
                      ),
                    )
                    .toList(),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('添加'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (topic == null || topic.isEmpty) return;
    final clean = topic.replaceAll('#', '').trim();
    if (clean.isEmpty) return;
    final text = _contentController.text;
    if (_contentController.text.contains('#$clean')) return;
    _contentController.text = text.isEmpty ? '#$clean ' : '$text #$clean ';
    _contentController.selection = TextSelection.fromPosition(
      TextPosition(offset: _contentController.text.length),
    );
    setState(() {});
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      _toast('正文还是空的，写点内容再发布');
      if (_scroll.hasClients) {
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut);
      }
      return;
    }
    final provider = ListenableProvider.of(context);
    setState(() {
      _busy = true;
      _uploadHint = _images.isEmpty ? '发布中…' : '准备上传…';
    });

    // 先把本地配图传到后端，换成可跨设备访问的地址（未接后端时原样返回）
    final images = await ImageUploadService.uploadAll(
      List<String>.from(_images),
      onProgress: (done, total) {
        if (!mounted) return;
        setState(() {
          _uploadHint = done >= total ? '发布中…' : '上传图片 $done/$total';
        });
      },
    );
    if (!mounted) return;
    // 配图没换成网络地址就发出去，别人那边只会看到一片空白，宁愿拦下来重试
    if (ImageUploadService.hasLocal(images) && ImageUploadService.canUpload) {
      setState(() {
        _busy = false;
        _uploadHint = null;
      });
      _toast('图片没传上去，先检查网络再发一次（图太大的话换一张）');
      return;
    }
    if (_images.isNotEmpty) setState(() => _uploadHint = '发布中…');

    try {
      await provider.posts.addPost(
        authorName: provider.auth.remoteUser?.nickname ??
            provider.auth.currentAccount?.nickname ??
            'Swiftie_13',
        content: _contentController.text.trim(),
        tag: _tag,
        images: images,
      );
      await provider.user.addPoints(10, '发布帖子');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _uploadHint = null;
      });
      _toast('发布失败：${e.message}');
      return;
    } catch (e) {
      // 兜底：任何没预料到的异常都要把按钮放回来，不能让页面卡在「发布中…」
      if (!mounted) return;
      setState(() {
        _busy = false;
        _uploadHint = null;
      });
      _toast('发布没成功：$e，再点一次试试');
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = false);
    Navigator.of(context).pop();
    messenger.showSnackBar(const SnackBar(content: Text('已发布')));
  }

  @override
  Widget build(BuildContext context) {
    final hotTopics = TopicUtils.rank(ListenableProvider.of(context).posts.posts);

    return Scaffold(
      appBar: AppBar(
        title: const Text('发帖'),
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
          controller: _scroll,
          padding: const EdgeInsets.all(AppSpacing.paddingPage),
          children: [
            // 分类标签
            Wrap(
              spacing: AppSpacing.gapSmall,
              children: _tags.map((tag) {
                final active = tag == _tag;
                return ChoiceChip(
                  label: Text(tag),
                  selected: active,
                  onSelected: (_) => setState(() => _tag = tag),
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
              controller: _contentController,
              maxLines: 6,
              minLines: 4,
              decoration: const InputDecoration(
                hintText: '分享你的 Swiftie 心情、演唱会回忆或专辑感想…\n带上 #话题 会出现在话题榜里',
                alignLabelWithHint: true,
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '写点内容再发布吧' : null,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            // 话题与图片操作
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => _addTopic(hotTopics),
                  icon: const Icon(Icons.tag, size: 16),
                  label: const Text('添加话题'),
                ),
                const SizedBox(width: AppSpacing.gapSmall),
                OutlinedButton.icon(
                  onPressed: _pickImage,
                  icon: const Icon(Icons.image_outlined, size: 16),
                  label: Text('图片 ${_images.length}/3'),
                ),
              ],
            ),
            if (_images.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.gapSmall),
              SizedBox(
                height: 90,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _images.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) => Stack(
                    children: [
                      AppImage(
                        path: _images[i],
                        width: 90,
                        height: 90,
                        radius: AppSpacing.radiusImage,
                      ),
                      Positioned(
                        right: 2,
                        top: 2,
                        child: GestureDetector(
                          onTap: () => setState(() => _images.removeAt(i)),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                              color: Colors.black54,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.close,
                              size: 14,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.gapMedium),
            Text(
              '帖子与图片只保存在本机；接入后端后可同步到账号下。',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }
}
