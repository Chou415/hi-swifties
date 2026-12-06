import 'package:flutter/material.dart';

import '../data/auth_api.dart';
import '../data/draft_store.dart';
import '../data/image_upload.dart';
import '../data/topic_utils.dart';
import '../main.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'auth_page.dart';

/// 发帖页：正文 + 九宫格配图 + 版式（横版 / 竖版）+ 分类话题
class ComposePostPage extends StatefulWidget {
  const ComposePostPage({super.key, this.draft});

  /// 从草稿箱继续编辑时回填；为空表示全新发帖。
  final DraftItem? draft;

  @override
  State<ComposePostPage> createState() => _ComposePostPageState();
}

class _ComposePostPageState extends State<ComposePostPage> {
  static const int _maxImages = 9;
  static const int _maxChars = 500;

  final _contentController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final List<String> _images = [];

  String _tag = '专辑';
  String _layout = 'auto';
  bool _busy = false;
  String? _uploadHint;

  static const List<String> _tags = ['专辑', '巡演', '歌曲', '日常'];

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    if (d != null) {
      _contentController.text = d.content;
      _tag = d.tag.isEmpty ? '专辑' : d.tag;
      final layout = d.extra['layout']?.toString();
      if (layout == 'wide' || layout == 'tall') _layout = layout!;
      _images.addAll(d.images);
    }
    _contentController.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    setState(() {}); // 字数与发布按钮状态
  }

  @override
  void dispose() {
    _contentController.removeListener(_onTextChanged);
    _contentController.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _requireLogin() async {
    final auth = ListenableProvider.of(context).auth;
    if (!auth.usingBackend || auth.isLoggedIn) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('先登录再发'),
        content: const Text('登录后帖子会存到你的账号里，换手机、重装 App 都不会丢。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('再看看')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('去登录')),
        ],
      ),
    );
    if (go == true && mounted) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthPage()));
    }
  }

  Future<void> _saveDraft() async {
    final content = _contentController.text.trim();
    if (content.isEmpty && _images.isEmpty) {
      _toast('先写点内容或加张图再存草稿');
      return;
    }
    await DraftStore.instance.savePostDraft(
      id: widget.draft?.id,
      content: content,
      tag: _tag,
      layout: _layout,
      images: List<String>.from(_images),
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('草稿已保存')));
  }

  Future<void> _pickImage() async {
    if (_images.length >= _maxImages) {
      _toast('最多选择 $_maxImages 张图片');
      return;
    }
    final path = await NativeBridge.pickImage();
    if (path == null || !mounted) return;
    setState(() => _images.add(path));
  }

  void _previewImage(int index) {
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (ctx) => GestureDetector(
        onTap: () => Navigator.of(ctx).pop(),
        child: InteractiveViewer(
          child: Center(child: AppImage(path: _images[index], fit: BoxFit.contain)),
        ),
      ),
    );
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
          TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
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
    if (text.contains('#$clean')) return;
    _contentController.text = text.isEmpty ? '#$clean ' : '$text #$clean ';
    _contentController.selection = TextSelection.fromPosition(
      TextPosition(offset: _contentController.text.length),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      _toast('正文还是空的，写点内容再发布');
      if (_scroll.hasClients) {
        _scroll.animateTo(0, duration: const Duration(milliseconds: 240), curve: Curves.easeOut);
      }
      return;
    }

    final provider = ListenableProvider.of(context);
    final auth = provider.auth;
    if (auth.usingBackend && !auth.isLoggedIn) {
      await _requireLogin();
      if (!mounted) return;
      if (!auth.isLoggedIn) {
        _toast('登录后才能发布');
        return;
      }
    }

    setState(() {
      _busy = true;
      _uploadHint = _images.isEmpty ? '发布中…' : '准备上传…';
    });

    final images = await ImageUploadService.uploadAll(
      List<String>.from(_images),
      onProgress: (done, total) {
        if (!mounted) return;
        setState(() => _uploadHint = done >= total ? '发布中…' : '上传图片 $done/$total');
      },
    );
    if (!mounted) return;

    // 配图没换成网络地址就发出去，别人那边只会看到一片空白，宁愿拦下来重试
    if (ImageUploadService.hasLocal(images) && ImageUploadService.canUpload) {
      setState(() {
        _busy = false;
        _uploadHint = null;
      });
      _toast('图片没传上去：${ImageUploadService.lastError ?? '网络异常'}');
      return;
    }

    try {
      await provider.posts.addPost(
        authorName: auth.displayName.isEmpty ? 'Swiftie' : auth.displayName,
        content: _contentController.text.trim(),
        tag: _tag,
        layout: _layout,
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
      if (!mounted) return;
      setState(() {
        _busy = false;
        _uploadHint = null;
      });
      _toast('发布没成功：$e，再点一次试试');
      return;
    }

    if (!mounted) return;
    if (widget.draft != null) {
      await DraftStore.instance.deleteDraft(widget.draft!.id);
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = false);
    Navigator.of(context).pop();
    messenger.showSnackBar(const SnackBar(content: Text('已发布')));
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final hotTopics = TopicUtils.rank(provider.posts.posts);
    final text = _contentController.text;
    final canPublish = text.trim().isNotEmpty && !_busy;

    return Scaffold(
      appBar: AppBar(
        title: const Text('发布帖子'),
        actions: [
          TextButton.icon(
            onPressed: _busy ? null : _saveDraft,
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('草稿'),
            style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: FilledButton(
                onPressed: canPublish ? _submit : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor: AppColors.primarySoft,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Text(
                  _busy ? (_uploadHint ?? '发布中…') : '发布',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            // 正文
            Container(
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _contentController,
                    maxLines: null,
                    minLines: 5,
                    maxLength: _maxChars,
                    style: const TextStyle(fontSize: 15, height: 1.55),
                    decoration: const InputDecoration(
                      hintText: '分享今天和 Taylor 有关的小事…\n带上 #话题 会出现在话题榜里',
                      alignLabelWithHint: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      counterText: '',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? '写点内容再发布吧' : null,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${text.length}/$_maxChars',
                      style: AppTextStyles.captionStyle(context),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.gapCard),

            // 图片九宫格
            _buildImageGrid(),
            const SizedBox(height: AppSpacing.gapCard),

            // 版式
            _buildLayoutPicker(),
            const SizedBox(height: AppSpacing.gapCard),

            // 分类
            Text('分类', style: AppTextStyles.captionStyle(context)),
            const SizedBox(height: 8),
            Wrap(
              spacing: AppSpacing.gapSmall,
              runSpacing: 8,
              children: _tags.map((tag) {
                final active = tag == _tag;
                return ChoiceChip(
                  label: Text(tag),
                  selected: active,
                  onSelected: (_) => setState(() => _tag = tag),
                  showCheckmark: false,
                  backgroundColor: Theme.of(context).cardTheme.color,
                  selectedColor: AppColors.primary,
                  labelStyle: TextStyle(
                    fontSize: 13,
                    color: active ? Colors.white : Theme.of(context).colorScheme.onSurface,
                  ),
                  side: BorderSide(
                    color: active ? AppColors.primary : AppColors.primarySoft,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            Text(
              ApiConfig.hasBackend
                  ? '发布会同步到你的账号，换设备也能看到。'
                  : '当前是离线模式，帖子只存在本机。',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _buildToolbar(hotTopics),
    );
  }

  Widget _buildImageGrid() {
    final cells = <Widget>[
      ..._images.asMap().entries.map((e) => _imageCell(e.key)),
      if (_images.length < _maxImages) _addCell(),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      children: cells,
    );
  }

  Widget _imageCell(int index) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: () => _previewImage(index),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppSpacing.radiusImage),
            child: AppImage(path: _images[index], fit: BoxFit.cover),
          ),
        ),
        Positioned(
          right: 4,
          top: 4,
          child: GestureDetector(
            onTap: () => setState(() => _images.removeAt(index)),
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: const Icon(Icons.close, size: 14, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Widget _addCell() {
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.primaryLight,
          borderRadius: BorderRadius.circular(AppSpacing.radiusImage),
          border: Border.all(color: AppColors.primarySoft),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add_photo_alternate_outlined, color: AppColors.primary, size: 26),
            const SizedBox(height: 4),
            Text(
              '${_images.length}/$_maxImages',
              style: const TextStyle(fontSize: 11, color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLayoutPicker() {
    const options = [
      ('auto', '自适应', '按图片比例'),
      ('wide', '横版', '16:9 大图'),
      ('tall', '竖版', '3:4 长图'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('图片版式', style: AppTextStyles.captionStyle(context)),
        const SizedBox(height: 8),
        Row(
          children: options.map((o) {
            final active = _layout == o.$1;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _layout = o.$1),
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: active ? AppColors.primary : Theme.of(context).cardTheme.color,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusImage),
                    border: Border.all(color: active ? AppColors.primary : AppColors.primarySoft),
                  ),
                  child: Column(
                    children: [
                      Text(
                        o.$2,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: active ? Colors.white : AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        o.$3,
                        style: TextStyle(
                          fontSize: 10.5,
                          color: active ? Colors.white70 : AppColors.textHint,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildToolbar(List<TopicStat> hotTopics) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Theme.of(context).cardTheme.color,
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            _toolButton(Icons.tag, '话题', () => _addTopic(hotTopics)),
            const SizedBox(width: 8),
            _toolButton(Icons.image_outlined, '图片', _pickImage),
            const Spacer(),
            Text(
              _busy ? (_uploadHint ?? '发布中…') : '每天发一条，记录你的 Era',
              style: AppTextStyles.captionStyle(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolButton(IconData icon, String label, VoidCallback onTap) {
    return TextButton.icon(
      onPressed: _busy ? null : onTap,
      icon: Icon(icon, size: 17, color: AppColors.primary),
      label: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        backgroundColor: AppColors.primaryLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
