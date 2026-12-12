import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'data/api_client.dart';
import 'data/auth_api.dart';
import 'data/auth_store.dart';
import 'data/comment_store.dart';
import 'data/favorite_store.dart';
import 'data/follow_store.dart';
import 'data/local_record_store.dart';
import 'data/news_store.dart';
import 'data/post_store.dart';
import 'data/story_store.dart';
import 'data/track_store.dart';
import 'data/user_album_store.dart';
import 'data/user_store.dart';
import 'data/user_sync.dart';
import 'data/video_store.dart';
import 'pages/auth_page.dart';
import 'pages/community_page.dart';
import 'pages/compose_post_page.dart';
import 'pages/follow_page.dart';
import 'pages/home_page.dart';
import 'pages/news_page.dart';
import 'pages/profile_page.dart';
import 'pages/splash_page.dart';
import 'pages/video_edit_page.dart';
import 'services/image_prep.dart';
import 'data/image_upload.dart';
import 'theme/app_colors.dart';
import 'widgets/update_watcher.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';

/// 本地预览开关：`--dart-define=PREVIEW_HOME=true` 时跳过登录直奔主界面，
/// 只用于截图验收，正式包不带这个 define。
const bool kPreviewHome = bool.fromEnvironment('PREVIEW_HOME');

/// Hi, Swifties —— Taylor Swift 粉丝站 Flutter App 入口
///
/// 启动过程拆成两步：先立刻渲染一层品牌启动壳（保证任何情况下都不会白屏），
/// 再异步初始化数据。初始化或首帧渲染出问题时，直接把错误显示在屏幕上，
/// 方便在真机上定位，而不是留一片白。
void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // 图片缓存调大：信息流一屏就有十几张图，默认 100MB/1000 张容易被反复淘汰，
  // 来回滑动时同一张图会重复下载、重新解码，表现就是"图片一直在转圈"。
  PaintingBinding.instance.imageCache
    ..maximumSize = 300
    ..maximumSizeBytes = 200 << 20;

  // 单个 Widget build 出错时，用可见的错误页替代默认灰块
  ErrorWidget.builder = (FlutterErrorDetails details) {
    return StartupErrorScreen(
      title: '界面渲染出错',
      detail: details.exceptionAsString(),
      stack: details.stack?.toString() ?? '',
    );
  };

  FlutterError.onError = (FlutterErrorDetails details) {
    debugPrint('[FlutterError] ${details.exceptionAsString()}');
    debugPrint('${details.stack}');
  };

  runApp(const BootstrapGate());
}

/// 启动壳：先出画面，再初始化数据
class BootstrapGate extends StatefulWidget {
  const BootstrapGate({super.key});

  @override
  State<BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<BootstrapGate> {
  final List<String> _failed = [];
  String _stage = '正在启动';

  bool _ready = false;
  Object? _error;
  String _errorStack = '';

  late FavoriteStore store;
  late LocalRecordStore records;
  late AuthStore auth;
  late PostStore posts;
  late CommentStore comments;
  late NewsStore news;
  late UserStore user;
  late UserAlbumStore userAlbums;
  late TrackStore tracks;
  late VideoStore videos;
  late FollowStore follow;
  late StoryStore stories;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _load(String label, Future<void> Function() task) async {
    if (mounted) setState(() => _stage = label);
    try {
      // 任何一步最多等 6 秒，卡住就跳过，避免启动壳一直转圈
      await task().timeout(const Duration(seconds: 6));
    } catch (e) {
      _failed.add('$label：$e');
      debugPrint('[启动] $label 加载失败，已跳过：$e');
    }
  }

  Future<void> _boot() async {
    try {
      store = FavoriteStore();
      records = LocalRecordStore();
      auth = AuthStore();
      posts = PostStore();
      comments = CommentStore();
      news = NewsStore();
      user = UserStore();
      userAlbums = UserAlbumStore();
      tracks = TrackStore();
      videos = VideoStore();
      follow = FollowStore();
      stories = StoryStore();

      // 先探一次后端：连不上就整程走本地，避免每个请求都卡 15 秒
      await ThemeController.instance.load(); // 深色模式选择，先于首帧
      await ApiConfig.loadRuntimeBase(); // 读用户手动填过的服务器地址
      await ApiConfig.probe();
      debugPrint('[启动] 后端可达=${ApiConfig.hasBackend} ${ApiConfig.probeError ?? ''}');

      await _load('收藏', store.load);
      await _load('记录', records.load);
      await _load('账号', auth.load);
      ApiClient.instance.tokenProvider = () => auth.token;
      posts.onCommentTotals = comments.applyCommentTotals;
      await _load('帖子', posts.load);
      await _load('评论', comments.load);
      await _load('资讯', news.load);
      await _load('用户', user.load);

      // 账号云同步：积分/签到/收藏跟着账号走，换机、重装、清缓存都能还原
      UserSync.bind(auth: auth, user: user, favorites: store);
      await _load('云同步', UserSync.pullMerge);

      final remoteUser = auth.remoteUser;
      if (remoteUser != null) {
        try {
          await user.adoptRemoteProfile(
            nickname: remoteUser.nickname,
            bio: remoteUser.bio,
            avatar: remoteUser.avatar,
            cover: remoteUser.cover,
          );
        } catch (e) {
          debugPrint('[启动] 补齐服务端资料失败：$e');
        }

        // 服务端没头像、本机有：补传一次，别让「换个手机头像就没了」重演
        try {
          final remoteAvatar = (remoteUser.avatar ?? '').trim();
          final localAvatar = user.avatarPath;
          if (remoteAvatar.isEmpty &&
              localAvatar.isNotEmpty &&
              !localAvatar.startsWith('http') &&
              !localAvatar.startsWith('assets/') &&
              ImageUploadService.canUpload) {
            final prepared = await prepareImageForUpload(localAvatar);
            final url = prepared == null
                ? await ImageUploadService.upload(localAvatar)
                : await ImageUploadService.uploadBytes(prepared.bytes, mime: prepared.mime);
            if (url != null) {
              await auth.updateRemoteProfile(avatar: url);
              await user.saveProfile(
                nickname: user.nickname,
                bio: user.bio,
                avatarPath: url,
                coverPath: user.coverPath,
              );
              debugPrint('[启动] 本机头像已补传到服务器');
            }
          }
        } catch (e) {
          debugPrint('[启动] 头像补传失败：$e');
        }
      }
      await _load('投稿专辑', userAlbums.load);
      await _load('单曲收藏', tracks.load);
      await _load('视频', videos.load);
      await _load('关注', follow.load);
      await _load('故事', stories.load);

      if (!mounted) return;
      setState(() => _ready = true);
    } catch (e, st) {
      debugPrint('[启动] 致命错误：$e\n$st');
      if (!mounted) return;
      setState(() {
        _error = e;
        _errorStack = st.toString();
      });
    }
  }

  void _retry() {
    setState(() {
      _error = null;
      _errorStack = '';
      _failed.clear();
      _ready = false;
    });
    _boot();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return StartupErrorScreen(
        title: '启动失败',
        detail: '$_error',
        stack: _errorStack,
        onRetry: _retry,
      );
    }
    if (_ready) {
      return HiSwiftiesApp(
        store: store,
        records: records,
        auth: auth,
        posts: posts,
        comments: comments,
        news: news,
        user: user,
        userAlbums: userAlbums,
        tracks: tracks,
        videos: videos,
        follow: follow,
        stories: stories,
      );
    }
    return _BootSplash(stage: _stage, failed: _failed);
  }
}

/// 启动壳画面：品牌渐变 + 进度，任何平台都能第一时间看到
class _BootSplash extends StatelessWidget {
  final String stage;
  final List<String> failed;

  const _BootSplash({required this.stage, required this.failed});

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: const Color(0xFFFFF5F6),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ShaderMask(
                shaderCallback: (rect) => const LinearGradient(
                  colors: [
                    Color(0xFFE63946),
                    Color(0xFFFF8C69),
                    Color(0xFFB565D8),
                  ],
                ).createShader(rect),
                child: const Text(
                  'Hi, Swifties',
                  style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Taylor Swift 粉丝站 · 2006 – 2026',
                style: TextStyle(fontSize: 13, color: Colors.pink.shade300),
              ),
              const SizedBox(height: 26),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(
                  strokeWidth: 2.4,
                  valueColor: AlwaysStoppedAnimation(Color(0xFFE5636E)),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                '正在载入$stage…',
                style: const TextStyle(fontSize: 12, color: Color(0xFF9C878F)),
              ),
              if (failed.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 18, left: 28, right: 28),
                  child: Text(
                    failed.join('\n'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 10,
                      color: Color(0xFFB08B94),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 启动/渲染异常页：把错误摊开给用户看，也方便截图反馈
class StartupErrorScreen extends StatelessWidget {
  final String title;
  final String detail;
  final String stack;
  final VoidCallback? onRetry;

  const StartupErrorScreen({
    super.key,
    required this.title,
    required this.detail,
    this.stack = '',
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Material(
        color: const Color(0xFFFFF5F6),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Hi, Swifties',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFFE5636E),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF2B2128),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: SingleChildScrollView(
                    child: Text(
                      stack.isEmpty ? detail : '$detail\n\n$stack',
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1.5,
                        color: Color(0xFF5C4E54),
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
                if (onRetry != null)
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onRetry,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE5636E),
                      ),
                      child: const Text('重试'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class HiSwiftiesApp extends StatelessWidget {
  final FavoriteStore store;
  final LocalRecordStore records;
  final AuthStore auth;
  final PostStore posts;
  final CommentStore comments;
  final NewsStore news;
  final UserStore user;
  final UserAlbumStore userAlbums;
  final TrackStore tracks;
  final VideoStore videos;
  final FollowStore follow;
  final StoryStore stories;

  const HiSwiftiesApp({
    super.key,
    required this.store,
    required this.records,
    required this.auth,
    required this.posts,
    required this.comments,
    required this.news,
    required this.user,
    required this.userAlbums,
    required this.tracks,
    required this.videos,
    required this.follow,
    required this.stories,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableProvider(
      store: store,
      records: records,
      auth: auth,
      posts: posts,
      comments: comments,
      news: news,
      user: user,
      userAlbums: userAlbums,
      tracks: tracks,
      videos: videos,
      follow: follow,
      stories: stories,
      child: ListenableBuilder(
        listenable: ThemeController.instance,
        builder: (context, _) => MaterialApp(
        title: 'Hi, Swifties',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeController.instance.mode,
        home: UpdateWatcher(
          child: kPreviewHome ? const MainScaffold() : const AuthGate(),
        ),
        ),
      ),
    );
  }
}

/// 启动路由：先经过启动页，由启动页按登录态分流
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return const SplashPage();
  }
}

/// 轻量 ChangeNotifier 提供器（避免额外依赖 provider 包）
///
/// 内部订阅所有 store 的通知：任何一个 store 变了就换一份新的数据快照，
/// 依赖它的页面自动重建。以前是纯 InheritedWidget，点赞/关注/收藏只改了内存、
/// 界面不刷新，看起来就像「点了没反应」。
class ListenableProvider extends StatefulWidget {
  final ChangeNotifier store;
  final ChangeNotifier records;
  final AuthStore auth;
  final PostStore posts;
  final CommentStore comments;
  final NewsStore news;
  final UserStore user;
  final UserAlbumStore userAlbums;
  final TrackStore tracks;
  final VideoStore videos;
  final FollowStore follow;
  final StoryStore stories;
  final Widget child;

  const ListenableProvider({
    super.key,
    required this.store,
    required this.records,
    required this.auth,
    required this.posts,
    required this.comments,
    required this.news,
    required this.user,
    required this.userAlbums,
    required this.tracks,
    required this.videos,
    required this.follow,
    required this.stories,
    required this.child,
  });

  static _ProviderData of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_ProviderScope>();
    assert(scope != null, 'ListenableProvider not found in context');
    return scope!.data;
  }

  @override
  State<ListenableProvider> createState() => _ListenableProviderState();
}

/// 页面拿到的数据快照（字段和旧版 ListenableProvider 一致）
class _ProviderData {
  final ChangeNotifier store;
  final ChangeNotifier records;
  final AuthStore auth;
  final PostStore posts;
  final CommentStore comments;
  final NewsStore news;
  final UserStore user;
  final UserAlbumStore userAlbums;
  final TrackStore tracks;
  final VideoStore videos;
  final FollowStore follow;
  final StoryStore stories;

  const _ProviderData({
    required this.store,
    required this.records,
    required this.auth,
    required this.posts,
    required this.comments,
    required this.news,
    required this.user,
    required this.userAlbums,
    required this.tracks,
    required this.videos,
    required this.follow,
    required this.stories,
  });
}

class _ProviderScope extends InheritedWidget {
  final _ProviderData data;

  const _ProviderScope({required this.data, required super.child});

  @override
  bool updateShouldNotify(_ProviderScope oldWidget) => data != oldWidget.data;
}

class _ListenableProviderState extends State<ListenableProvider> {
  late _ProviderData _data;
  final List<ChangeNotifier> _sources = [];
  bool _refreshScheduled = false;

  @override
  void initState() {
    super.initState();
    _data = _snapshot();
    _sources.addAll([
      widget.store,
      widget.records,
      widget.auth,
      widget.posts,
      widget.comments,
      widget.news,
      widget.user,
      widget.userAlbums,
      widget.tracks,
      widget.videos,
      widget.follow,
    ]);
    for (final s in _sources) {
      s.addListener(_onStoreChanged);
    }
  }

  @override
  void dispose() {
    for (final s in _sources) {
      s.removeListener(_onStoreChanged);
    }
    super.dispose();
  }

  _ProviderData _snapshot() => _ProviderData(
        store: widget.store,
        records: widget.records,
        auth: widget.auth,
        posts: widget.posts,
        comments: widget.comments,
        news: widget.news,
        user: widget.user,
        userAlbums: widget.userAlbums,
        tracks: widget.tracks,
        videos: widget.videos,
        follow: widget.follow,
        stories: widget.stories,
      );

  void _onStoreChanged() {
    // 数据变化常常发生在构建过程中，推到下一帧再刷新，避免 build 里 setState
    if (!mounted || _refreshScheduled) return;
    _refreshScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshScheduled = false;
      if (!mounted) return;
      setState(() => _data = _snapshot());
    });
  }

  @override
  Widget build(BuildContext context) {
    return _ProviderScope(data: _data, child: widget.child);
  }
}

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  int _index = 0;

  static const List<Widget> _pages = [
    HomePage(),
    CommunityPage(),
    FollowPage(),
    ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) {
    // 桌面/平板访问时收成手机宽度居中，避免内容被无限拉宽
    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Scaffold(
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            extendBody: true,
            body: IndexedStack(index: _index, children: _pages),
            bottomNavigationBar: _SoftBottomBar(
              index: _index,
              onSelect: (i) => setState(() => _index = i),
              onCompose: _compose,
            ),
          ),
        ),
      ),
    );
  }

  void _compose() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.sheet(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '发布',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _ComposeTile(
                      icon: Icons.edit_note,
                      title: '发图文',
                      subtitle: '配图 + 话题',
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const ComposePostPage(),
                        ));
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ComposeTile(
                      icon: Icons.movie_creation_outlined,
                      title: '发视频',
                      subtitle: '相册选片 + 水印',
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => const VideoEditPage(),
                        ));
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 小红书式通栏底栏：白底 + 顶部细分割线 + 图标文字 + 中央红色发布键
class _SoftBottomBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onSelect;
  final VoidCallback onCompose;

  const _SoftBottomBar({
    required this.index,
    required this.onSelect,
    required this.onCompose,
  });

  @override
  Widget build(BuildContext context) {
    // 网页版底栏贴近屏幕底只留 10；安卓端按系统手势条 / 三键栏高度整体抬高，
    // 不再让导航条压在手势条上。
    final double safeBottom = kIsWeb ? 0.0 : MediaQuery.viewPaddingOf(context).bottom;
    final double inset = kIsWeb ? 10.0 : (safeBottom > 0 ? safeBottom + 4.0 : 10.0);

    return Container(
      color: Colors.white,
      padding: EdgeInsets.only(bottom: inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: 0.5, color: const Color(0xFFF0E4E6)),
          SizedBox(
            height: 54,
            child: Row(
              children: [
                _NavItem(
                  icon: Icons.home_outlined,
                  activeIcon: Icons.home_rounded,
                  label: '首页',
                  active: index == 0,
                  onTap: () => onSelect(0),
                ),
                _NavItem(
                  icon: Icons.grid_view_rounded,
                  activeIcon: Icons.grid_view_rounded,
                  label: '社区',
                  active: index == 1,
                  onTap: () => onSelect(1),
                ),
                Expanded(
                  child: Center(
                    child: GestureDetector(
                      onTap: onCompose,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 52,
                        height: 34,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF2442),
                          borderRadius: BorderRadius.circular(11),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33FF2442),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const Icon(Icons.add_rounded,
                            color: Colors.white, size: 26),
                      ),
                    ),
                  ),
                ),
                _NavItem(
                  icon: Icons.favorite_border_rounded,
                  activeIcon: Icons.favorite_rounded,
                  label: '关注',
                  active: index == 2,
                  onTap: () => onSelect(2),
                ),
                _NavItem(
                  icon: Icons.person_outline_rounded,
                  activeIcon: Icons.person_rounded,
                  label: '我的',
                  active: index == 3,
                  onTap: () => onSelect(3),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? const Color(0xFFE5636E) : const Color(0xFF8E8288);
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(active ? activeIcon : icon, size: 23, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                height: 1.1,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposeTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ComposeTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF4F4),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 22, color: const Color(0xFFF2635F)),
            const SizedBox(height: 8),
            Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: AppColors.textHint),
            ),
          ],
        ),
      ),
    );
  }
}