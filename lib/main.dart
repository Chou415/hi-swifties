import 'package:flutter/material.dart';

import 'data/api_client.dart';
import 'data/auth_store.dart';
import 'data/comment_store.dart';
import 'data/favorite_store.dart';
import 'data/follow_store.dart';
import 'data/local_record_store.dart';
import 'data/news_store.dart';
import 'data/post_store.dart';
import 'data/track_store.dart';
import 'data/user_album_store.dart';
import 'data/user_store.dart';
import 'data/video_store.dart';
import 'pages/auth_page.dart';
import 'pages/community_page.dart';
import 'pages/follow_page.dart';
import 'pages/home_page.dart';
import 'pages/news_page.dart';
import 'pages/profile_page.dart';
import 'pages/splash_page.dart';
import 'theme/app_theme.dart';

/// 单个仓库加载失败时仅记录日志，不阻断 App 启动，避免白屏。
Future<void> _safeLoad(Future<void> Function() task, String label) async {
  try {
    await task();
  } catch (e) {
    debugPrint('[启动] $label 加载失败，已跳过：$e');
  }
}

/// Hi, Swifties —— Taylor Swift 粉丝站 Flutter App 入口
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = FavoriteStore();
  final records = LocalRecordStore();
  final auth = AuthStore();
  final posts = PostStore();
  final comments = CommentStore();
  final news = NewsStore();
  final user = UserStore();
  final userAlbums = UserAlbumStore();
  final tracks = TrackStore();
  final videos = VideoStore();
  final follow = FollowStore();
  await _safeLoad(store.load, '收藏');
  await _safeLoad(records.load, '记录');
  await _safeLoad(auth.load, '账号');
  // 登录态就绪后再注入 token，供社区 / 资讯 / 认证接口复用
  ApiClient.instance.tokenProvider = () => auth.token;
  posts.onCommentTotals = comments.applyCommentTotals;
  await _safeLoad(posts.load, '帖子');
  await _safeLoad(comments.load, '评论');
  await _safeLoad(news.load, '资讯');
  await _safeLoad(user.load, '用户');
  // 用服务端资料补齐本机空白字段，换设备登录也能看到昵称和头像
  final remoteUser = auth.remoteUser;
  if (remoteUser != null) {
    try {
      await user.adoptRemoteProfile(
        nickname: remoteUser.nickname,
        bio: remoteUser.bio,
        avatar: remoteUser.avatar,
      );
    } catch (e) {
      debugPrint('[启动] 补齐服务端资料失败：$e');
    }
  }
  await _safeLoad(userAlbums.load, '投稿专辑');
  await _safeLoad(tracks.load, '单曲收藏');
  await _safeLoad(videos.load, '视频');
  await _safeLoad(follow.load, '关注');
  runApp(HiSwiftiesApp(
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
  ));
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
      child: MaterialApp(
        title: 'Hi, Swifties',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        home: const AuthGate(),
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
class ListenableProvider extends InheritedWidget {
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
    required super.child,
  });

  static ListenableProvider of(BuildContext context) {
    final widget =
        context.dependOnInheritedWidgetOfExactType<ListenableProvider>();
    assert(widget != null, 'ListenableProvider not found in context');
    return widget!;
  }

  @override
  bool updateShouldNotify(ListenableProvider oldWidget) =>
      store != oldWidget.store ||
      records != oldWidget.records ||
      auth != oldWidget.auth ||
      posts != oldWidget.posts ||
      comments != oldWidget.comments ||
      news != oldWidget.news ||
      user != oldWidget.user ||
      userAlbums != oldWidget.userAlbums ||
      tracks != oldWidget.tracks ||
      videos != oldWidget.videos ||
      follow != oldWidget.follow;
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
    NewsPage(),
    ProfilePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _index,
        type: BottomNavigationBarType.fixed,
        onTap: (i) => setState(() => _index = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.album_outlined),
            label: '首页',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_bubble_outline),
            label: '社区',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.favorite_border),
            label: '关注',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.article_outlined),
            label: '资讯',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.person_outline),
            label: '我的',
          ),
        ],
      ),
    );
  }
}
