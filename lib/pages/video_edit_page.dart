import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../data/auth_api.dart';
import '../data/draft_store.dart';
import '../data/image_upload.dart';
import '../data/video_upload.dart';
import '../main.dart';
import '../models/video_item.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'auth_page.dart';

/// 投稿视频（编辑页）。
///
/// 发布前可设置：
/// - 基础：封面、标题、简介、话题
/// - 参数：画幅比例、画质、倍速、时长
/// - 文字水印：内容、位置、透明度、字号
/// - 字幕：多条时间段字幕
/// 顶部实时预览，所见即所得。
class VideoEditPage extends StatefulWidget {
  const VideoEditPage({super.key, this.draft});

  /// 从草稿箱继续编辑时回填；为空表示全新投稿。
  final DraftItem? draft;

  @override
  State<VideoEditPage> createState() => _VideoEditPageState();
}

class _VideoEditPageState extends State<VideoEditPage> {
  final _formKey = GlobalKey<FormState>();
  final _scroll = ScrollController();
  final _titleController = TextEditingController();
  final _urlController = TextEditingController();
  final _descController = TextEditingController();
  final _durationController = TextEditingController();
  final _watermarkController = TextEditingController(text: 'Hi, Swifties');
  final _subtitleTextController = TextEditingController();
  final _subStartController = TextEditingController(text: '00:00');
  final _subEndController = TextEditingController(text: '00:03');

  VideoType _type = VideoType.live;
  String? _coverPath;
  String? _videoPath; // 相册选中的视频本地路径
  String? _remoteUrl; // 传上云端后的公网直链
  bool _uploading = false;
  double _uploadProgress = 0;
  bool _busy = false;
  bool _checkedLogin = false;

  String _ratio = '9:16';
  String _quality = '1080p';
  double _speed = 1.0;

  /// 选中视频后识别到的真实分辨率（仅用于提示，画幅仍就近映射到三个预设）
  Size? _detectedSize;

  WatermarkPosition _watermarkPosition = WatermarkPosition.bottomLeft;
  double _watermarkOpacity = 0.65;
  double _watermarkSize = 14;

  final List<VideoSubtitle> _subtitles = [];

  @override
  void initState() {
    super.initState();
    final d = widget.draft;
    if (d == null) return;
    _titleController.text = d.title;
    _descController.text = d.content;
    _type = VideoTypeX.fromName(d.tag, VideoType.live);
    if (d.images.isNotEmpty) _coverPath = d.images.first;
    final ex = d.extra;
    _videoPath = ex['videoPath']?.toString();
    if (d.url.startsWith('http')) _remoteUrl = d.url;
    _urlController.text = d.url;
    _durationController.text = ex['duration']?.toString() ?? '';
    _ratio = ex['ratio']?.toString() ?? _ratio;
    _quality = ex['quality']?.toString() ?? _quality;
    _speed = (ex['speed'] as num?)?.toDouble() ?? _speed;
    final savedWatermark = ex['watermarkText']?.toString();
    if (savedWatermark != null) _watermarkController.text = savedWatermark;
    _watermarkPosition =
        WatermarkPositionX.fromName(ex['watermarkPosition']?.toString());
    _watermarkOpacity =
        (ex['watermarkOpacity'] as num?)?.toDouble() ?? _watermarkOpacity;
    _watermarkSize =
        (ex['watermarkSize'] as num?)?.toDouble() ?? _watermarkSize;
    final subs = ex['subtitles'] as List?;
    if (subs != null) {
      _subtitles.addAll(subs
          .map((e) => VideoSubtitle.fromJson((e as Map).cast<String, dynamic>())));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    for (final c in [
      _titleController,
      _urlController,
      _descController,
      _durationController,
      _watermarkController,
      _subtitleTextController,
      _subStartController,
      _subEndController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checkedLogin) return;
    _checkedLogin = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _ensureLogin());
  }

  /// 进页先确认有登录凭证：后端模式下没 token 就引导去登录，
  /// 避免成员白选一段视频，上传时才被拦在「先登录再上传视频」。
  Future<void> _ensureLogin() async {
    if (!mounted) return;
    final auth = ListenableProvider.of(context).auth;
    if (!auth.usingBackend || (auth.token != null && auth.token!.isNotEmpty)) {
      return;
    }

    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('先登录再发视频'),
        content: const Text('登录后视频会存到你的账号里，换手机、重装 App 都不会丢。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('再看看'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('去登录'),
          ),
        ],
      ),
    );
    if (go == true && mounted) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AuthPage()),
      );
    }
    if (!mounted) return;
    final still = ListenableProvider.of(context).auth;
    if (still.usingBackend && (still.token == null || still.token!.isEmpty)) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _saveDraft() async {
    final title = _titleController.text.trim();
    final hasVideo = (_videoPath ?? '').isNotEmpty || _urlController.text.trim().isNotEmpty;
    if (title.isEmpty && !hasVideo) {
      _toast('先选好视频或写个标题再存草稿');
      return;
    }
    await DraftStore.instance.saveVideoDraft(
      id: widget.draft?.id,
      title: title,
      description: _descController.text.trim(),
      type: _type.name,
      cover: _coverPath ?? '',
      url: (_remoteUrl ?? _urlController.text).trim(),
      videoPath: _videoPath ?? '',
      extra: {
        'duration': _durationController.text,
        'ratio': _ratio,
        'quality': _quality,
        'speed': _speed,
        'watermarkText': _watermarkController.text,
        'watermarkPosition': _watermarkPosition.name,
        'watermarkOpacity': _watermarkOpacity,
        'watermarkSize': _watermarkSize,
        'subtitles': _subtitles.map((e) => e.toJson()).toList(),
      },
    );
    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('草稿已保存')));
  }

  Future<void> _pickCover() async {
    final path = await NativeBridge.pickImage();
    if (path == null || !mounted) return;
    setState(() => _coverPath = path);
  }

  Future<void> _pickVideo() async {
    final path = await NativeBridge.pickVideo();
    if (path == null || !mounted) return;
    setState(() {
      _videoPath = path;
      _remoteUrl = null;
      _uploadProgress = 0;
      _urlController.text = path;
      _detectedSize = null;
    });
    await _detectVideoRatio(path);
    await _uploadVideo();
  }

  /// 读视频真实分辨率，就近映射到 9:16 / 1:1 / 16:9，
  /// 避免横屏视频被默认当成竖屏、播放时两边被裁。
  Future<void> _detectVideoRatio(String path) async {
    VideoPlayerController? controller;
    try {
      controller = kIsWeb
          ? VideoPlayerController.networkUrl(Uri.parse(path))
          : VideoPlayerController.file(File(path));
      await controller.initialize().timeout(const Duration(seconds: 8));
      final size = controller.value.size;
      if (!mounted || size.width <= 0 || size.height <= 0) return;
      final ar = size.width / size.height;
      double dist(double a, double b) => (math.log(a) - math.log(b)).abs();
      const presets = {'9:16': 9 / 16, '1:1': 1.0, '16:9': 16 / 9};
      var best = '9:16';
      var bestDist = double.infinity;
      presets.forEach((k, v) {
        final d = dist(ar, v);
        if (d < bestDist) {
          bestDist = d;
          best = k;
        }
      });
      setState(() {
        _detectedSize = size;
        _ratio = best;
      });
    } catch (_) {
      // 识别失败不阻塞投稿，用户仍可手动选画幅
    } finally {
      await controller?.dispose();
    }
  }

  /// 选完就传：本地路径别人打不开，只有云端直链才能被其他粉丝看见、才能内播。
  Future<void> _uploadVideo() async {
    final path = _videoPath;
    if (path == null || path.isEmpty || _uploading) return;
    setState(() {
      _uploading = true;
      _uploadProgress = 0;
    });
    try {
      final url = await VideoUploader.upload(
        path,
        onProgress: (v) {
          if (!mounted) return;
          setState(() => _uploadProgress = v.clamp(0.0, 1.0).toDouble());
        },
      );
      if (!mounted) return;
      setState(() {
        _remoteUrl = url;
        _urlController.text = url;
        _uploadProgress = 1;
      });
      _toast('传好了，点右上角「发布」');
    } catch (e) {
      if (!mounted) return;
      setState(() => _uploadProgress = 0);
      _toast('$e');
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  double _parseTime(String raw) {
    final parts = raw.trim().split(':');
    if (parts.length == 2) {
      final m = int.tryParse(parts[0]) ?? 0;
      final s = int.tryParse(parts[1]) ?? 0;
      return (m * 60 + s).toDouble();
    }
    return double.tryParse(raw.trim()) ?? 0;
  }

  void _addSubtitle() {
    final text = _subtitleTextController.text.trim();
    if (text.isEmpty) {
      _toast('先写一句字幕内容');
      return;
    }
    final start = _parseTime(_subStartController.text);
    final end = _parseTime(_subEndController.text);
    if (end <= start) {
      _toast('结束时间要大于开始时间');
      return;
    }
    setState(() {
      _subtitles.add(VideoSubtitle(start: start, end: end, text: text));
      _subtitleTextController.clear();
      _subStartController.text = _fmt(end);
      _subEndController.text = _fmt(end + 3);
    });
  }

  String _fmt(double s) {
    final m = (s ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).floor().toString().padLeft(2, '0');
    return '$m:$sec';
  }

  Future<void> _submit() async {
    if (_uploading) {
      _toast('视频还在传，进度条走完再点发布');
      return;
    }
    final authCheck = ListenableProvider.of(context).auth;
    if (authCheck.usingBackend &&
        (authCheck.token == null || authCheck.token!.isEmpty)) {
      _toast('请先登录再发视频');
      return;
    }
    // 选过视频但云端还没回地址：这时候发出去，别人打不开
    if ((_videoPath ?? '').isNotEmpty &&
        (_remoteUrl ?? '').isEmpty &&
        !_urlController.text.trim().startsWith('http')) {
      _toast('视频还没传到云端，稍等一下再点发布');
      return;
    }
    if (!_formKey.currentState!.validate()) {
      _toast('标题还没填，填完再点发布');
      if (_scroll.hasClients) {
        _scroll.animateTo(0,
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOut);
      }
      return;
    }
    final provider = ListenableProvider.of(context);
    setState(() => _busy = true);

    // 封面处理也放进 try：安卓原生通道偶尔会抛异常，
    // 一旦漏出去，按钮就会永远停在「发布中…」，看着就像点了没反应。
    try {
      String? cover = _coverPath;
      if (cover != null && cover.isNotEmpty) {
        final saved = await NativeBridge.saveLocalImage(cover);
        if (saved != null && saved.isNotEmpty) cover = saved;

        // 封面必须传到服务器：只存手机本地路径的话，别人和重装后的自己都看不到。
        final remoteCover = await ImageUploadService.upload(cover);
        if (remoteCover != null && remoteCover.startsWith('http')) {
          cover = remoteCover;
        } else if (ImageUploadService.canUpload) {
          if (!mounted) return;
          setState(() => _busy = false);
          _toast('封面没传上去：${ImageUploadService.lastError ?? '网络异常'}');
          return;
        }
      }
      await provider.videos.addVideo(
        title: _titleController.text,
        type: _type,
        description: _descController.text.trim().isEmpty
            ? _titleController.text.trim()
            : _descController.text,
        url: (_remoteUrl != null && _remoteUrl!.isNotEmpty)
            ? _remoteUrl!
            : ((_videoPath != null && _videoPath!.isNotEmpty)
                ? _videoPath!
                : _urlController.text),
        coverAsset: cover ?? '',
        duration: _durationController.text,
        authorId: provider.auth.currentAccount?.email ?? '',
        authorName: provider.user.nickname.isEmpty
            ? 'Swifties'
            : provider.user.nickname,
        authorAvatar: provider.user.avatarPath,
        ratio: _ratio,
        quality: _quality,
        speed: _speed,
        watermarkText: _watermarkController.text,
        watermarkPosition: _watermarkPosition,
        watermarkOpacity: _watermarkOpacity,
        watermarkSize: _watermarkSize,
        subtitles: List<VideoSubtitle>.from(_subtitles),
      );
      await provider.user.addPoints(10, '投稿视频');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('发布失败：${e.message}');
      return;
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('发布失败：$e');
      return;
    }
    if (!mounted) return;
    if (widget.draft != null) {
      await DraftStore.instance.deleteDraft(widget.draft!.id);
    }
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = false);
    Navigator.of(context).pop(true);
    messenger.showSnackBar(const SnackBar(content: Text('已发布到社区')));
  }

  Alignment _alignOf(WatermarkPosition p) {
    switch (p) {
      case WatermarkPosition.topLeft:
        return Alignment.topLeft;
      case WatermarkPosition.topRight:
        return Alignment.topRight;
      case WatermarkPosition.center:
        return Alignment.center;
      case WatermarkPosition.bottomRight:
        return Alignment.bottomRight;
      case WatermarkPosition.bottomLeft:
        return Alignment.bottomLeft;
    }
  }

  @override
  Widget build(BuildContext context) {
    final double ar = _ratio == '16:9'
        ? 16 / 9
        : _ratio == '1:1'
            ? 1
            : 9 / 16;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: '取消',
          icon: const Icon(Icons.close_rounded, size: 22),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
        ),
        title: const Text('发布视频',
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
                onPressed: _busy ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  disabledBackgroundColor: Theme.of(context).colorScheme.primaryContainer,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 7),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                ),
                child: Text(_busy ? '发布中…' : '发布',
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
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
          padding: const EdgeInsets.all(AppSpacing.paddingPage),
          children: [
            // —— 预览 ——
            Center(
              child: GestureDetector(
                onTap: _pickCover,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 340),
                    color: Colors.black,
                    child: AspectRatio(
                      aspectRatio: ar,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          AppImage(path: _coverPath, fit: BoxFit.cover),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [Color(0x33000000), Color(0xB3000000)],
                              ),
                            ),
                          ),
                          if (_coverPath == null)
                            const Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.add_photo_alternate_outlined,
                                      color: Colors.white54, size: 34),
                                  SizedBox(height: 6),
                                  Text('点击选择封面',
                                      style: TextStyle(
                                          color: Colors.white54,
                                          fontSize: 12)),
                                ],
                              ),
                            ),
                          // 水印预览
                          if (_watermarkController.text.trim().isNotEmpty)
                            Align(
                              alignment: _alignOf(_watermarkPosition),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Opacity(
                                  opacity: _watermarkOpacity,
                                  child: Text(
                                    _watermarkController.text,
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: _watermarkSize,
                                      fontWeight: FontWeight.w600,
                                      shadows: const [
                                        Shadow(
                                            color: Colors.black54,
                                            blurRadius: 3),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          // 字幕预览
                          if (_subtitles.isNotEmpty)
                            Positioned(
                              left: 10,
                              right: 10,
                              bottom: 16,
                              child: Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.black54,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    _subtitles.first.text,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                        color: Colors.white, fontSize: 12),
                                  ),
                                ),
                              ),
                            ),
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                '$_ratio · $_quality',
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 10.5),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickCover,
                    icon: const Icon(Icons.image_outlined, size: 17),
                    label: const Text('选封面图'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFE5636E),
                      side: const BorderSide(color: Color(0x33E5636E)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickVideo,
                    icon: Icon(
                      _videoPath == null
                          ? Icons.video_library_outlined
                          : Icons.check_circle_outline,
                      size: 17,
                    ),
                    label: Text(_videoPath == null
                        ? '从相册选视频'
                        : (_uploading ? '上传中…' : '已选视频')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFE5636E),
                      side: const BorderSide(color: Color(0x33E5636E)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (_uploading || _remoteUrl != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: _remoteUrl != null ? 1.0 : _uploadProgress,
                  minHeight: 5,
                  backgroundColor: const Color(0x22E5636E),
                  color: const Color(0xFFE5636E),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _remoteUrl != null
                    ? '已上传到云端 · 别人也能看了'
                    : '正在上传 ${(_uploadProgress * 100).toStringAsFixed(0)}% · 别切走',
                style: AppTextStyles.captionStyle(context),
              ),
            ],
            const SizedBox(height: 6),
            Center(
              child: Text(
                _videoPath == null
                    ? '相册选视频自动上传，60MB 以内的长视频也能传；也可以只填外链'
                    : (_remoteUrl != null
                        ? '视频来自相册 · 已传云端，封面可另选'
                        : '视频来自相册 · 上传没成功，可重新选一次'),
                textAlign: TextAlign.center,
                style: AppTextStyles.captionStyle(context),
              ),
            ),
            const SizedBox(height: AppSpacing.gapMedium),

            // —— 基础信息 ——
            _SectionTitle(title: '基础信息'),
            Wrap(
              spacing: AppSpacing.gapSmall,
              runSpacing: AppSpacing.gapSmall,
              children: VideoType.values.map((t) {
                final active = t == _type;
                return ChoiceChip(
                  label: Text(t.topicTag),
                  selected: active,
                  onSelected: (_) => setState(() => _type = t),
                  backgroundColor: Theme.of(context).colorScheme.surface,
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
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _titleController,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                hintText: '给视频起个标题（必填）',
                hintStyle: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? '起个标题吧' : null,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _urlController,
              decoration: const InputDecoration(
                labelText: '视频链接（选填）',
                hintText: '直链 mp4 可在 App 内播放；B站 / YouTube 会跳浏览器',
              ),
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _descController,
              maxLines: 3,
              minLines: 2,
              decoration: const InputDecoration(
                labelText: '简介（选填）',
                hintText: '看点、出处、拍摄背景…',
                alignLabelWithHint: true,
              ),
              // 简介选填：不填就用标题顶上，别在这儿卡住发布
              validator: (_) => null,
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            TextFormField(
              controller: _durationController,
              decoration: const InputDecoration(
                labelText: '时长（选填）',
                hintText: '例如 3:42',
              ),
            ),
            const SizedBox(height: AppSpacing.gapMedium),

            // —— 画面参数 ——
            _SectionTitle(title: '画面参数'),
            _LabelRow(label: '画幅'),
            Wrap(
              spacing: 8,
              children: ['9:16', '16:9', '1:1'].map((r) {
                final active = r == _ratio;
                return ChoiceChip(
                  label: Text(r),
                  selected: active,
                  onSelected: (_) => setState(() => _ratio = r),
                  backgroundColor: Theme.of(context).colorScheme.surface,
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
            if (_detectedSize != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  '已识别视频实际尺寸 ${_detectedSize!.width.round()}×${_detectedSize!.height.round()}，已按比例选好画幅，也可以手动调整',
                  style: AppTextStyles.captionStyle(context).copyWith(
                    color: AppColors.primary,
                    fontSize: 11.5,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.gapSmall),
            _LabelRow(label: '画质'),
            Wrap(
              spacing: 8,
              children: ['720p', '1080p', '2K', '4K'].map((q) {
                final active = q == _quality;
                return ChoiceChip(
                  label: Text(q),
                  selected: active,
                  onSelected: (_) => setState(() => _quality = q),
                  backgroundColor: Theme.of(context).colorScheme.surface,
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
            const SizedBox(height: AppSpacing.gapSmall),
            _LabelRow(label: '倍速 ${_speed}x'),
            Slider(
              value: _speed,
              min: 0.5,
              max: 2.0,
              divisions: 3,
              activeColor: AppColors.primary,
              label: '${_speed}x',
              onChanged: (v) => setState(() => _speed = v),
            ),
            const SizedBox(height: AppSpacing.gapMedium),

            // —— 文字水印 ——
            _SectionTitle(title: '文字水印'),
            TextFormField(
              controller: _watermarkController,
              decoration: const InputDecoration(
                labelText: '水印文字',
                hintText: '例如 @HiSwifties / 站内 ID',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppSpacing.gapSmall),
            _LabelRow(label: '位置'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: WatermarkPosition.values.map((p) {
                final active = p == _watermarkPosition;
                return ChoiceChip(
                  label: Text(p.label),
                  selected: active,
                  onSelected: (_) => setState(() => _watermarkPosition = p),
                  backgroundColor: Theme.of(context).colorScheme.surface,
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
            _LabelRow(label: '透明度 ${(_watermarkOpacity * 100).round()}%'),
            Slider(
              value: _watermarkOpacity,
              min: 0.1,
              max: 1.0,
              divisions: 9,
              activeColor: AppColors.primary,
              onChanged: (v) => setState(() => _watermarkOpacity = v),
            ),
            _LabelRow(label: '字号 ${_watermarkSize.round()}'),
            Slider(
              value: _watermarkSize,
              min: 10,
              max: 28,
              divisions: 9,
              activeColor: AppColors.primary,
              onChanged: (v) => setState(() => _watermarkSize = v),
            ),
            const SizedBox(height: AppSpacing.gapMedium),

            // —— 字幕 ——
            _SectionTitle(title: '字幕（${_subtitles.length} 条）'),
            for (int i = 0; i < _subtitles.length; i++)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                ),
                child: Row(
                  children: [
                    Text(
                      _subtitles[i].range,
                      style: AppTextStyles.captionStyle(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _subtitles[i].text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.bodyStyle(context),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setState(() => _subtitles.removeAt(i)),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                SizedBox(
                  width: 64,
                  child: TextField(
                    controller: _subStartController,
                    decoration: const InputDecoration(
                      labelText: '开始',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 64,
                  child: TextField(
                    controller: _subEndController,
                    decoration: const InputDecoration(
                      labelText: '结束',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _subtitleTextController,
                    decoration: const InputDecoration(
                      hintText: '字幕内容',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _addSubtitle(),
                  ),
                ),
                IconButton(
                  onPressed: _addSubtitle,
                  icon: const Icon(Icons.add_circle, color: AppColors.primary),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.gapMedium),
            Text(
              '视频文件请用外链分享；画面参数、水印与字幕会保存在账号下，粉丝打开时按你的设置渲染。',
              style: AppTextStyles.captionStyle(context),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 14,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.accentPurple],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 6),
          Text(title, style: AppTextStyles.titleCardStyle(context)),
        ],
      ),
    );
  }
}

class _LabelRow extends StatelessWidget {
  final String label;
  const _LabelRow({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(label, style: AppTextStyles.captionStyle(context)),
    );
  }
}
