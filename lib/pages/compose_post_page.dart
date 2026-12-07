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
    final r = await NativeBridge.pickImageResult();
    if (!mounted) return;
    if (!r.ok) {
      // 取消不打扰，真失败要说清原因，不能点了没反应
      final msg = r.error ?? '选图失败';
      if (!msg.contains('取消')) _toast(msg);
      return;
    }
    setState(() => _images.add(r.path!));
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
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          tooltip: '取消',
          icon: const Icon(Icons.close_rounded, size: 22),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
        ),
        title: const Text('发布笔记',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: '存草稿',
            onPressed: _busy ? null : _saveDraft,
            icon: const Icon(Icons.bookmark_add_outlined, size: 21),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: FilledButton(
                onPressed: canPublish ? _submit : null,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor: scheme.primaryContainer,
                  foregroundColor: Colors.white,
                  disabledForegroundColor: scheme.onSurfaceVariant,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: Text(
                  _busy ? (_uploadHint ?? '发布中…') : '发布',
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
        bottom: _busy
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            // 图片先放最上面，发笔记的第一眼就是图
            _buildImageGrid(),
            const SizedBox(height: 14),

            // 正文
            Container(
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(16),
              ),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _contentController,
                    maxLines: null,
                    minLines: 6,
                    maxLength: _maxChars,
                    style: TextStyle(fontSize: 15, height: 1.55, color: scheme.onSurface),
                    decoration: InputDecoration(
                      hintText: '分享你的 Taylor 时刻…\n带上 #话题，同好更容易刷到你',
                      hintStyle: TextStyle(fontSize: 15, height: 1.55, color: scheme.onSurfaceVariant),
                      alignLabelWithHint: true,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      counterText: '',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? '写点内容再发布吧' : null,
                  ),
                  Row(
                    children: [
                      InkWell(
                        onTap: _busy ? null : () => _addTopic(hotTopics),
                        borderRadius: BorderRadius.circular(14),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                          decoration: BoxDecoration(
                            border: Border.all(color: scheme.outlineVariant),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.tag_rounded, size: 14, color: scheme.onSurfaceVariant),
                              const SizedBox(width: 3),
                              Text('话题',
                                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text('${text.length}/$_maxChars',
                          style: AppTextStyles.captionStyle(context)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            _buildLayoutPicker(),
            const SizedBox(height: 16),

            Text('分类', style: AppTextStyles.captionStyle(context)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _tags.map((tag) {
                final active = tag == _tag;
                return GestureDetector(
                  onTap: () => setState(() => _tag = tag),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: active ? AppColors.primary : scheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: active ? AppColors.primary : scheme.outlineVariant,
                      ),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(
                        fontSize: 13,
                        color: active ? Colors.white : scheme.onSurface,
                        fontWeight: active ? FontWeight.w600 : FontWeight.normal,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),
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
    final scheme = Theme.of(context).colorScheme;
    final cells = <Widget>[
      ..._images.asMap().entries.map((e) => _imageCell(e.key)),
      if (_images.length < _maxImages) _addCell(),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      children: cells
          .map((c) => ClipRRect(borderRadius: BorderRadius.circular(10), child: c))
          .toList(),
    );
  }

  Widget _imageCell(int index) {
    return Stack(
      fit: StackFit.expand,
      children: [
        GestureDetector(
          onTap: () => _previewImage(index),
          child: AppImage(path: _images[index], fit: BoxFit.cover),
        ),
        if (index == 0)
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text('封面', style: TextStyle(fontSize: 10, color: Colors.white)),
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
              child: const Icon(Icons.close, size: 13, color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Widget _addCell() {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: _pickImage,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          border: Border.all(color: scheme.outlineVariant),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_rounded, color: scheme.onSurfaceVariant, size: 26),
            const SizedBox(height: 2),
            Text(
              '${_images.length}/$_maxImages',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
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
    final scheme = Theme.of(context).colorScheme;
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
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: active ? scheme.primaryContainer : scheme.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: active ? AppColors.primary : scheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    children: [
                      Text(
                        o.$2,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: active ? AppColors.primary : scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        o.$3,
                        style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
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
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(top: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.4))),
        ),
        child: Row(
          children: [
            _toolButton(Icons.image_outlined, '图片', _pickImage),
            _toolButton(Icons.tag_rounded, '话题', () => _addTopic(hotTopics)),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Text(
                _busy ? (_uploadHint ?? '发布中…') : '一条笔记，记录你的 Era',
                style: AppTextStyles.captionStyle(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolButton(IconData icon, String label, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return TextButton.icon(
      onPressed: _busy ? null : onTap,
      icon: Icon(icon, size: 18, color: scheme.onSurface),
      label: Text(label, style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant)),
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
