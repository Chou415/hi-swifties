import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../app_version.dart';
import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../services/native_bridge.dart';
import '../data/auth_store.dart';
import '../data/favorite_store.dart';
import '../data/guess_bank.dart';
import '../data/guess_progress.dart';
import '../data/local_record_store.dart';
import '../main.dart';
import '../models/post.dart';
import '../models/video_item.dart';
import '../services/app_update.dart';
import '../services/diag_log.dart';
import '../services/ip_location.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/theme_controller.dart';
import '../utils/video_url.dart';
import '../widgets/app_image.dart';
import '../widgets/ui_kit.dart';
import '../widgets/update_sheet.dart';
import 'auth_page.dart';
import 'badges_page.dart';
import 'daigou_shop_page.dart';
import 'change_password_page.dart';
import 'compose_post_page.dart';
import 'edit_profile_page.dart';
import 'faq_page.dart';
import 'honors_page.dart';
import '../config/pay_feature.dart';
import 'membership_page.dart';
import 'find_user_page.dart';
import 'favorites_page.dart';
import 'guess_cards_page.dart';
import 'guess_song_page.dart';
import 'manage_manuscripts_page.dart';
import 'my_qr_page.dart';
import 'points_page.dart';
import 'post_detail_page.dart';
import 'release_admin_page.dart';
import 'records_page.dart';
import 'scan_qr_page.dart';
import 'search_page.dart';
import 'station_admin_page.dart';
import 'stats_page.dart';
import 'video_feed_page.dart';

/// 我的 · 设计版个人主页
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  /// 作品 / 视频 / 图文，对应小红书那排内容 tab
  int _contentTab = 0;
  static const List<String> _contentTabs = ['作品', '视频', '图文'];

  /// 自己的 Swiftie 号，登录后从 /auth/me 拉
  String _mySid = '';

  /// 公网 IP 归属地（省市），拿不到就留空显示占位
  String _ipCity = '';

  /// 猜歌档案：等级、称号、Era 卡
  GuessProgress? _guess;

  @override
  void initState() {
    super.initState();
    _loadSid();
    _loadIpCity();
    _loadGuess();
  }

  Future<void> _loadGuess() async {
    final g = await GuessProgress.load();
    if (mounted) setState(() => _guess = g);
  }

  Future<void> _loadIpCity() async {
    // 每次进「我的」都强制刷一次，换城市/切网络后不用等缓存过期
    final city = await IpLocation.resolve(force: true);
    if (mounted && city.isNotEmpty) setState(() => _ipCity = city);
  }

  Future<void> _loadSid() async {
    if ((ApiClient.instance.token ?? '').isEmpty) return;
    try {
      final data = await ApiClient.instance.get('/auth/me');
      final user = data is Map ? data['user'] : null;
      final sid = user is Map ? user['sid']?.toString() ?? '' : '';
      if (mounted && sid.isNotEmpty) setState(() => _mySid = sid);
    } catch (_) {
      // 拿不到号就先占位，不影响页面其它功能
    }
  }
  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (!mounted) return;
    setState(() {});
    _loadGuess();
  }

  /// 本机存的是文件路径、而线上有 http 头像时，优先用线上的：
  /// 文件可能在清缓存/换设备后就没了，直接用会显示成空白。
  String _preferredAvatar(String local, String? remote) {
    final r = (remote ?? '').trim();
    if (r.startsWith('http') &&
        (local.isEmpty || (!local.startsWith('http') && !local.startsWith('assets/')))) {
      return r;
    }
    return local.isNotEmpty ? local : r;
  }

  Future<void> _editProfile() async {
    final provider = ListenableProvider.of(context);
    final user = provider.user;
    final account = provider.auth.currentAccount;
    final remote = provider.auth.remoteUser;
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditProfilePage(
          initialNickname: user.nickname.isNotEmpty
              ? user.nickname
              : (remote?.nickname ?? account?.nickname ?? ''),
          initialBio: user.bio.isNotEmpty ? user.bio : (remote?.bio ?? ''),
          initialAvatar: _preferredAvatar(user.avatarPath, remote?.avatar),
          initialCover: user.coverPath.isNotEmpty
              ? user.coverPath
              : ((remote?.cover ?? '').trim()),
          email: account?.email ?? remote?.email,
        ),
      ),
    );
    if (changed == true && mounted) setState(() {});
  }

  Widget _guessSection(GuessProgress g) {
    final cards = g.cards;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(18),
        boxShadow: AppSpacing.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 26, height: 26,
                decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.graphic_eq_rounded, size: 15, color: AppColors.primary),
              ),
              const SizedBox(width: 7),
              const Text('猜歌档案', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              Text('Era 卡 ${cards.length}/${kGuessEras.length}',
                  style: const TextStyle(fontSize: 10.5, color: AppColors.textHint)),
              const Spacer(),
              GestureDetector(
                onTap: _pickGuessTitle,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
                  child: Text('Lv.${g.level} ${g.displayTitle}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.primary)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: kGuessEras.length,
              separatorBuilder: (_, __) => const SizedBox(width: 7),
              itemBuilder: (_, i) {
                final era = kGuessEras[i];
                final owned = cards.contains(era.id);
                return GestureDetector(
                  onTap: () => _open(GuessCardsPage(progress: g)),
                  child: Container(
                    width: 52,
                    decoration: BoxDecoration(
                      color: era.color2,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: owned
                          ? [BoxShadow(color: era.color.withValues(alpha: .22), blurRadius: 7, offset: const Offset(0, 3))]
                          : null,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(era.coverAsset, fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                                      colors: [era.color, era.color2]),
                                ),
                              )),
                          if (!owned)
                            Container(color: Colors.black.withValues(alpha: .42)),
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                                  colors: [Color(0x00000000), Color(0xB3000000)],
                                  stops: [.45, 1]),
                            ),
                          ),
                          Positioned(
                            left: 5, top: 5,
                            child: Icon(owned ? era.motif : Icons.lock_outline_rounded,
                                size: 10, color: Colors.white.withValues(alpha: .9)),
                          ),
                          Positioned(
                            left: 5, right: 5, bottom: 5,
                            child: Text(era.short,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 8.5, height: 1.05, fontWeight: FontWeight.w800,
                                    color: Colors.white.withValues(alpha: owned ? .96 : .72))),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickGuessTitle() async {
    final g = _guess;
    if (g == null) return;
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * .78),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        child: SingleChildScrollView(
          child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 34, height: 4,
                decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2))),
            ),
            const SizedBox(height: 14),
            const Text('挂一个猜歌头衔', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text('已解锁 ${g.unlockedTitles.length} / ${GuessProgress.levelTitles.length} 个，等级越高解锁越多',
                style: const TextStyle(fontSize: 11, color: AppColors.textHint)),
            const SizedBox(height: 12),
            for (final t in g.unlockedTitles) ...[
              GestureDetector(
                onTap: () => Navigator.of(context).pop(t),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 7),
                  padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
                  decoration: BoxDecoration(
                    color: g.displayTitle == t ? AppColors.primaryLight : AppColors.card(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: g.displayTitle == t ? AppColors.primary : AppColors.divider),
                  ),
                  child: Row(
                    children: [
                      Text(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      if (g.displayTitle == t)
                        const Icon(Icons.check_circle_rounded, size: 17, color: AppColors.primary)
                      else
                        Text('挂上', style: TextStyle(fontSize: 11, color: AppColors.textHint)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        ),
      ),
    );
    if (picked == null) return;
    await g.equipTitle(picked);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final auth = provider.auth;
    final user = provider.user;
    final account = auth.currentAccount;
    final remote = auth.remoteUser;

    final nickname = user.nickname.isNotEmpty
        ? user.nickname
        : (remote?.nickname ?? account?.nickname ?? '未登录');
    final avatarPath = _preferredAvatar(user.avatarPath, remote?.avatar);
    final rawBio = user.bio.isNotEmpty ? user.bio : (remote?.bio ?? '');
    final bio = rawBio.trim().isNotEmpty
        ? rawBio
        : (account == null && remote == null ? '登录后可同步数据' : '写一句简介，让其他 Swiftie 认识你');

    // 我发的内容
    final myPosts = provider.posts.posts
        .where((p) => p.authorName == nickname || p.authorId == account?.email)
        .toList();
    final myVideos = provider.videos.items
        .where((v) => v.authorName == nickname || v.authorId == account?.email)
        .toList();
    final myMedia = <Object>[...myPosts, ...myVideos];

    final likeTotal =
        myPosts.fold<int>(0, (a, p) => a + provider.posts.likesOf(p)) +
            myVideos.fold<int>(0, (a, v) => a + provider.videos.likeCountOf(v));
    final tabItems = _contentTab == 0
        ? myMedia
        : (_contentTab == 1 ? myVideos : myPosts);

    final coverUrl = user.coverPath.isNotEmpty
        ? user.coverPath
        : ((remote?.cover ?? '').trim());

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(bottom: bottomNavInset(context)),
          children: [
            // ——— 头图 + 资料（小红书式：大图打底、白色文字、数据一排）———
            Container(
              decoration: BoxDecoration(
                // 有封面就铺图，再压一层暗渐变保证白字可读；没封面沿用原来的粉紫渐变
                image: coverUrl.isEmpty
                    ? null
                    : DecorationImage(
                        image: NetworkImage(coverUrl),
                        fit: BoxFit.cover,
                        onError: (_, __) {},
                      ),
                gradient: LinearGradient(
                  colors: coverUrl.isEmpty
                      ? AppColors.backgroundGradient
                      : const [Color(0x33000000), Color(0x8C000000)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius:
                    BorderRadius.vertical(bottom: Radius.circular(26)),
              ),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GestureDetector(
                        onTap: _openDrawer,
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.menu_rounded,
                              color: Colors.white, size: 24),
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: (account == null && remote == null)
                            ? null
                            : _editProfile,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 7),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.42),
                              width: 0.8,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.edit_outlined,
                                  size: 13, color: Colors.white),
                              SizedBox(width: 5),
                              Text(
                                '编辑资料',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () => _open(const BadgesPage()),
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.workspace_premium_outlined,
                              color: Colors.white, size: 22),
                        ),
                      ),
                      const SizedBox(width: 2),
                      GestureDetector(
                        onTap: () => _open(MyQrPage(
                          sid: _mySid,
                          nickname: nickname,
                          avatar: avatarPath,
                          creator: remote?.creator == true,
                        )),
                        behavior: HitTestBehavior.opaque,
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.qr_code_2,
                              color: Colors.white, size: 22),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          shape: BoxShape.circle,
                        ),
                        child: ClipOval(
                          child: avatarPath.isEmpty
                              ? Container(
                                  width: 70,
                                  height: 70,
                                  color: AppColors.primaryLight,
                                  child: const Icon(Icons.person,
                                      color: AppColors.primary, size: 32),
                                )
                              : AppImage(
                                  path: avatarPath, width: 70, height: 70),
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    nickname,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                                if (remote?.creator == true) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.verified,
                                      size: 15, color: Color(0xFFFFE08A)),
                                ],
                              ],
                            ),
                            const SizedBox(height: 5),
                            if (_guess != null)
                              GestureDetector(
                                onTap: _pickGuessTitle,
                                behavior: HitTestBehavior.opaque,
                                child: Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: Colors.white.withValues(alpha: 0.36)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.graphic_eq_rounded, size: 11, color: Colors.white),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Lv.${_guess!.level} · ${_guess!.displayTitle}',
                                        style: const TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.w700),
                                      ),
                                      const SizedBox(width: 3),
                                      Icon(Icons.expand_more_rounded, size: 12, color: Colors.white.withValues(alpha: .8)),
                                    ],
                                  ),
                                ),
                              ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GestureDetector(
                                  onTap: _mySid.isEmpty ? null : _copySid,
                                  behavior: HitTestBehavior.opaque,
                                  child: Text(
                                    'Swiftie 号 ${_mySid.isEmpty ? "登录后生成" : _mySid}',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: Colors.white.withValues(alpha: 0.9),
                                    ),
                                  ),
                                ),
                                if (_mySid.isNotEmpty) ...[
                                  const SizedBox(width: 5),
                                  GestureDetector(
                                    onTap: _copySid,
                                    behavior: HitTestBehavior.opaque,
                                    child: Icon(Icons.copy_rounded,
                                        size: 12.5,
                                        color: Colors.white
                                            .withValues(alpha: 0.85)),
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => _open(MyQrPage(
                                      sid: _mySid,
                                      nickname: nickname,
                                      avatar: avatarPath,
                                      creator: remote?.creator == true,
                                    )),
                                    behavior: HitTestBehavior.opaque,
                                    child: Icon(Icons.qr_code_2,
                                        size: 15,
                                        color: Colors.white
                                            .withValues(alpha: 0.95)),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'IP 属地 ${_ipCity.isEmpty ? '—' : _ipCity}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _HeaderStat(
                        value: '${provider.follow.follows.length}',
                        label: '关注',
                      ),
                      const SizedBox(width: 20),
                      _HeaderStat(
                        value:
                            '${remote?.followers ?? provider.follow.followers.length}',
                        label: '粉丝',
                      ),
                      const SizedBox(width: 20),
                      _HeaderStat(value: '$likeTotal', label: '获赞'),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    bio,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
                ],
              ),
            ),
            // ——— 三枚功能卡（浏览记录 / 稿件 / 小工具）———
            Transform.translate(
              offset: const Offset(0, -16),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    _ToolCard(
                      icon: Icons.history_rounded,
                      title: '浏览记录',
                      sub: '看过的作品',
                      onTap: () => _open(const HistoryPage()),
                    ),
                    const SizedBox(width: 8),
                    _ToolCard(
                      icon: Icons.folder_open_rounded,
                      title: '我的稿件',
                      sub: '草稿 · 已发布',
                      onTap: () => _open(const ManageManuscriptsPage()),
                    ),
                    const SizedBox(width: 8),
                    _ToolCard(
                      icon: Icons.widgets_outlined,
                      title: '小工具',
                      sub: '全部功能',
                      onTap: _openDrawer,
                    ),
                  ],
                ),
              ),
            ),
            if (_guess != null) _guessSection(_guess!),
            // ——— 内容区：tab + 双列瀑布 ———
            Container(
              margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: AppSpacing.cardShadow,
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 2, 6, 0),
                    child: Row(
                      children: [
                        for (int i = 0; i < _contentTabs.length; i++)
                          GestureDetector(
                            onTap: () => setState(() => _contentTab = i),
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 10),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _contentTabs[i],
                                    style: TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: _contentTab == i
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: _contentTab == i
                                          ? Theme.of(context).colorScheme.onSurface
                                          : AppColors.textHint,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  Container(
                                    height: 3,
                                    width: 18,
                                    decoration: BoxDecoration(
                                      color: _contentTab == i
                                          ? AppColors.primary
                                          : Colors.transparent,
                                      borderRadius: BorderRadius.circular(2),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        const Spacer(),
                        IconButton(
                          tooltip: '搜索',
                          onPressed: () => _open(const SearchPage()),
                          icon: const Icon(Icons.search,
                              size: 21, color: AppColors.textHint),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF4EAEB)),
                  if (tabItems.isEmpty)
                    _publishPrompt()
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        childAspectRatio: 0.8,
                      ),
                      itemCount: tabItems.length,
                      itemBuilder: (context, i) {
                        final m = tabItems[i];
                        if (m is Post) {
                          return _WorkTile(
                            image: m.images.isNotEmpty ? m.images.first : null,
                            label: m.tag ?? '图文',
                            badge: '${provider.posts.likesOf(m)}',
                            onTap: () => _open(PostDetailPage(post: m)),
                          );
                        }
                        final v = m as VideoItem;
                        return _WorkTile(
                          image: effectiveVideoCover(
                            coverAsset: v.coverAsset,
                            url: v.url,
                          ),
                          label: v.type.label,
                          badge: '${v.plays}',
                          isVideo: true,
                          onTap: () => _open(VideoFeedPage(
                            videos: provider.videos.items,
                            initialIndex:
                                provider.videos.items.indexOf(v),
                          )),
                        );
                      },
                    ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 30),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.favorite, size: 12, color: AppColors.primarySoft),
                      const SizedBox(width: 6),
                      Text(
                        '服务器资金支持',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.2,
                          color: AppColors.textHint,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.favorite, size: 12, color: AppColors.primarySoft),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'evermore · 小时钟同学',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '谢谢你们，让 Swifties 一直在线',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.textHint),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 内容区空态：小红书那条「分享你的日常」引导
  Widget _publishPrompt() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 6),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
        decoration: BoxDecoration(
          color: const Color(0xFFFBF3F4),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.auto_awesome,
                  size: 18, color: AppColors.primary),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '分享你的魔法日常',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  SizedBox(height: 3),
                  Text(
                    '发第一条作品，让同好找到你',
                    style:
                        TextStyle(fontSize: 11.5, color: AppColors.textHint),
                  ),
                ],
              ),
            ),
            GestureDetector(
              onTap: () => _open(const ComposePostPage()),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Text(
                  '去发布',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 诊断日志：把最近的选图/上传失败原因摊开，可一键复制发给站长
  void _showDiag() {
    final text = DiagLog.dump();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('诊断日志'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontSize: 12, height: 1.5),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              DiagLog.clear();
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已清空诊断记录')),
              );
            },
            child: const Text('清空'),
          ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已复制，可以直接发给站长')),
              );
            },
            child: const Text('复制'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  /// 手动检查更新：有新版本弹下载弹窗，没有就给个「已是最新」的提示
  Future<void> _pickThemeMode() async {
    final picked = await showDialog<ThemeMode>(
      context: context,
      builder: (ctx) {
        final current = ThemeController.instance.mode;
        Widget tile(ThemeMode mode, String label, String desc) => RadioListTile<ThemeMode>(
              value: mode,
              groupValue: current,
              title: Text(label),
              subtitle: Text(desc, style: const TextStyle(fontSize: 12)),
              onChanged: (v) => Navigator.of(ctx).pop(v),
            );
        return AlertDialog(
          title: const Text('外观'),
          contentPadding: const EdgeInsets.symmetric(vertical: 8),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              tile(ThemeMode.system, '跟随系统', '手机切深色，App 跟着切'),
              tile(ThemeMode.light, '浅色', '一直用薄荷奶白底'),
              tile(ThemeMode.dark, '深色', '夜里刷帖不刺眼'),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('取消')),
          ],
        );
      },
    );
    if (picked == null || !mounted) return;
    await ThemeController.instance.set(picked);
    if (mounted) setState(() {});
  }

  Future<void> _checkUpdate() async {
    if (!AppUpdateService.instance.supported) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('网页版刷新页面就是最新版')),
      );
      return;
    }
    final service = AppUpdateService.instance;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(content: Text('正在检查更新…'), duration: Duration(seconds: 1)),
    );
    final res = await service.checkDetailed();
    if (!mounted) return;
    final rel = res.release;
    if (rel == null) {
      messenger.showSnackBar(
        SnackBar(content: Text('连不上更新服务器：${res.summary}')),
      );
      _showUpdateDiagnosis(res);
      return;
    }
    if (res.healedBase.isNotEmpty) {
      messenger.showSnackBar(
        SnackBar(content: Text('旧地址 ${res.healedBase} 已失效，已自动切回默认服务器')),
      );
    }
    if (!service.isNewer(rel)) {
      messenger.showSnackBar(
        SnackBar(content: Text('已经是最新版 v$kAppVersion（build $kAppBuild）')),
      );
      return;
    }
    await UpdateSheet.show(context, rel, manual: true);
  }

  /// 检查更新失败时，把原因、地址、耗时摊开，方便一眼定位或截图反馈
  void _showUpdateDiagnosis(UpdateCheck res) {
    final lines = <String>[
      '原因：${res.summary}',
      '详情：${res.detail}',
      '请求地址：${res.base.isEmpty ? '（空）' : res.base}',
      '耗时：${res.millis} ms',
      '当前安装：v$kAppVersion（build $kAppBuild）',
      if (ApiConfig.hasRuntimeOverride) '注意：本机填过地址 ${ApiConfig.runtimeBase}，会盖掉默认地址',
      if (ApiConfig.probeError != null) '启动探测：${ApiConfig.probeError}',
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('检查更新失败'),
        content: SingleChildScrollView(
          child: Text(lines.join('\n'), style: const TextStyle(fontSize: 13, height: 1.6)),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final b = res.base.isEmpty ? ApiConfig.productionBase : res.base;
              await NativeBridge.openUrl('$b/download/');
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('浏览器下载'),
          ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: lines.join('\n')));
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('复制'),
          ),
          if (ApiConfig.hasRuntimeOverride)
            TextButton(
              onPressed: () async {
                await ApiConfig.saveRuntimeBase('');
                if (ctx.mounted) Navigator.of(ctx).pop();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('已清掉本机地址，恢复默认服务器，请再试一次')),
                  );
                }
              },
              child: const Text('恢复默认地址'),
            ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(
        width: 1,
        height: 26,
        color: const Color(0x14000000),
      );

  /// 复制我的 Swiftie 号
  Future<void> _copySid() async {
    if (_mySid.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: _mySid));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Swiftie 号已复制'),
        duration: Duration(seconds: 1),
      ),
    );
  }

  /// 小红书式左侧抽屉：所有功能入口收纳在这里，主页保持干净。
  void _openDrawer() {
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '关闭菜单',
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (dctx, animation, secondary) {
        return Align(
          alignment: Alignment.centerLeft,
          child: _ProfileDrawer(state: this),
        );
      },
      transitionBuilder: (dctx, animation, secondary, child) {
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(-1, 0),
            end: Offset.zero,
          ).animate(CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          )),
          child: child,
        );
      },
    );
  }
}

/// 「我的」页左侧抽屉：好友 / 创作 / 我的内容 / 官方代购 / 成长 / 设置与帮助，
/// 底部固定 扫一扫 · 帮助与客服 · 设置。功能与原主页六组入口一一对应，不丢项。
class _ProfileDrawer extends StatefulWidget {
  const _ProfileDrawer({required this.state});

  final _ProfilePageState state;

  @override
  State<_ProfileDrawer> createState() => _ProfileDrawerState();
}

class _ProfileDrawerState extends State<_ProfileDrawer> {
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 关抽屉后再跳页，避免新页面压在抽屉路由下面
  void _go(Widget page) {
    Navigator.of(context).pop();
    widget.state._open(page);
  }

  void _run(VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  void _scrollToSettings() {
    if (!_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final provider = ListenableProvider.of(s.context);
    final user = provider.user;
    final account = provider.auth.currentAccount;
    final remote = provider.auth.remoteUser;
    final favorites = (provider.store as FavoriteStore).favorites;
    final records = provider.records as LocalRecordStore;

    final nickname = user.nickname.isNotEmpty
        ? user.nickname
        : (remote?.nickname ?? account?.nickname ?? '未登录');
    final avatarPath = s._preferredAvatar(user.avatarPath, remote?.avatar);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppColors.darkBg : const Color(0xFFF6F0F1);

    return SizedBox(
      width: MediaQuery.of(context).size.width * 0.84,
      height: MediaQuery.of(context).size.height,
      child: Material(
        color: bg,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 8, 8, 4),
                child: Row(
                  children: [
                    const Text(
                      'Hi, Swifties',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      tooltip: '关闭',
                      icon: const Icon(Icons.close_rounded, size: 22),
                      color: AppColors.textHint,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  controller: _scroll,
                  padding: const EdgeInsets.only(top: 4, bottom: 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _EntryGroup(
                        title: '好友',
                        children: [
                          _Entry(
                            icon: Icons.qr_code_2,
                            title: '我的二维码',
                            trailing: '分享加好友',
                            onTap: () => _go(MyQrPage(
                              sid: s._mySid,
                              nickname: nickname,
                              avatar: avatarPath,
                              creator: remote?.creator == true,
                            )),
                          ),
                          _Entry(
                            icon: Icons.qr_code_scanner,
                            title: '扫一扫',
                            trailing: '扫码加好友',
                            onTap: () => _go(const ScanQrPage()),
                          ),
                          _Entry(
                            icon: Icons.person_add_alt_1_rounded,
                            title: '添加好友',
                            trailing: 'Swiftie 号 / 昵称',
                            onTap: () => _go(const FindUserPage()),
                          ),
                        ],
                      ),
                      _EntryGroup(
                        title: '创作',
                        children: [
                          _Entry(
                            icon: Icons.folder_outlined,
                            title: '稿件管理',
                            trailing: '草稿 · 已发布',
                            onTap: () => _go(const ManageManuscriptsPage()),
                          ),
                          _Entry(
                            icon: Icons.bar_chart,
                            title: '流量数据',
                            trailing: '${user.totalViews} 次浏览',
                            onTap: () => _go(const StatsPage()),
                          ),
                        ],
                      ),
                      _EntryGroup(
                        title: '我的内容',
                        children: [
                          _Entry(
                            icon: Icons.bookmark_outline,
                            title: '我的收藏',
                            trailing: '${favorites.length}',
                            onTap: () => _go(const FavoritesPage()),
                          ),
                          _Entry(
                            icon: Icons.history,
                            title: '浏览历史',
                            trailing: '${records.historyRecords.length}',
                            onTap: () => _go(const HistoryPage()),
                          ),
                          _Entry(
                            icon: Icons.headphones_outlined,
                            title: '听歌记录',
                            onTap: () => _go(const ListenRecordsPage()),
                          ),
                          _Entry(
                            icon: Icons.card_giftcard_outlined,
                            title: '心愿单周边',
                            onTap: () => _go(const WishlistPage()),
                          ),
                        ],
                      ),
                      // 付费功能开关：审核期间隐藏会员入口，代码保留
                      if (kPayFeatureEnabled)
                        _EntryGroup(
                          title: '会员与服务',
                          children: [
                            _Entry(
                              icon: Icons.workspace_premium_outlined,
                              title: '会员中心',
                              trailing: '会员 · 积分 · 装扮',
                              onTap: () => _go(const MembershipPage()),
                            ),
                          ],
                        ),
                      _EntryGroup(
                        title: '官方代购',
                        children: [
                          _Entry(
                            icon: Icons.storefront_outlined,
                            title: 'TaylorX 代购小店',
                            trailing: '正版拼团 · 直邮',
                            onTap: () => _go(const DaigouShopPage()),
                          ),
                        ],
                      ),
                      _EntryGroup(
                        title: '成长',
                        children: [
                          _Entry(
                            icon: Icons.bolt_outlined,
                            title: '积分中心',
                            trailing: '${user.points} 分 · Lv.${user.level}',
                            onTap: () => _go(const PointsPage()),
                          ),
                          _Entry(
                            icon: Icons.emoji_events_outlined,
                            title: '成就徽章墙',
                            onTap: () => _go(const BadgesPage()),
                          ),
                          _Entry(
                            icon: Icons.music_note_outlined,
                            title: '听前奏猜歌',
                            trailing: '12 Era · 闯关 PK',
                            onTap: () => _go(const GuessSongPage()),
                          ),
                        ],
                      ),
                      _EntryGroup(
                        title: '设置与帮助',
                        children: [
                          _Entry(
                            icon: Icons.dark_mode_outlined,
                            title: '深色模式',
                            trailing: ThemeController.instance.label,
                            onTap: () => _run(s._pickThemeMode),
                          ),
                          if (account?.email == '5669483@qq.com')
                            _Entry(
                              icon: Icons.admin_panel_settings_outlined,
                              title: '站长面板',
                              trailing: '码池 / 补货 / 审核员',
                              onTap: () => _go(const StationAdminPage()),
                            ),
                          _Entry(
                            icon: Icons.system_update_alt_rounded,
                            title: '检查更新',
                            trailing: 'v$kAppVersion',
                            onTap: () => _run(s._checkUpdate),
                            onLongPress: () =>
                                _go(const ReleaseAdminPage()),
                          ),
                          _Entry(
                            icon: Icons.bug_report_outlined,
                            title: '诊断日志',
                            trailing: DiagLog.length == 0
                                ? '暂无记录'
                                : '${DiagLog.length} 条',
                            onTap: () => _run(s._showDiag),
                          ),
                          _Entry(
                            icon: Icons.lock_outline_rounded,
                            title: '修改密码',
                            trailing: '安全设置',
                            onTap: () => _go(const ChangePasswordPage()),
                          ),
                          _Entry(
                            icon: Icons.emoji_events_outlined,
                            title: '荣誉纪念日',
                            trailing: '生日 · 周年 · 榜单',
                            onTap: () => _go(const HonorsPage()),
                          ),
                          _Entry(
                            icon: Icons.help_outline_rounded,
                            title: '常见问题',
                            trailing: '图文不显示、帖子丢了看这里',
                            onTap: () => _go(const FaqPage()),
                          ),
                          _Entry(
                            icon: Icons.logout,
                            title: '退出登录',
                            danger: true,
                            onTap: () => _run(() async {
                              await provider.auth.logout();
                              if (!s.context.mounted) return;
                              Navigator.of(s.context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) => const AuthPage(),
                                ),
                              );
                            }),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              _bottomBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.card(context),
        border: Border(
          top: BorderSide(color: AppColors.divider, width: 0.6),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _bottomBtn(Icons.qr_code_scanner, '扫一扫',
              () => _go(const ScanQrPage())),
          _bottomBtn(Icons.headset_mic_outlined, '帮助与客服',
              () => _go(const FaqPage())),
          _bottomBtn(Icons.settings_outlined, '设置', _scrollToSettings),
        ],
      ),
    );
  }

  Widget _bottomBtn(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              color: AppColors.primaryLight,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 22, color: AppColors.primary),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
                fontSize: 11, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.primarySoft),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _StatCell extends StatelessWidget {
  final String value;
  final String label;
  final VoidCallback onTap;

  const _StatCell({
    required this.value,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: AppColors.textHint),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaTile extends StatelessWidget {
  final String? image;
  final String label;

  const _MediaTile({required this.image, required this.label});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 86,
        height: 108,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image == null || image!.isEmpty)
              Container(color: AppColors.primaryLight)
            else
              AppImage(path: image),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0x99000000)],
                  stops: [0.5, 1],
                ),
              ),
            ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 7,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 黄V资深创作者卡片：粉丝满 200 可申请，站长审核
class _CreatorCard extends StatefulWidget {
  const _CreatorCard({required this.auth, required this.remote});

  final AuthStore auth;
  final AuthUser? remote;

  @override
  State<_CreatorCard> createState() => _CreatorCardState();
}

class _CreatorCardState extends State<_CreatorCard> {
  bool _busy = false;

  Future<void> _apply() async {
    setState(() => _busy = true);
    final err = await widget.auth.applyCreator();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(err ?? '申请已提交，等站长审核')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final remote = widget.remote;
    if (remote == null) return const SizedBox.shrink();

    final approved = remote.creator;
    final status = remote.creatorStatus ?? 'none';
    final followers = remote.followers;
    final enough = followers >= 200;

    String title;
    String desc;
    Color tint;
    IconData icon;
    if (approved) {
      title = '资深创作者';
      desc = '已认证 · 感谢你为 Swifties 写下的内容';
      tint = const Color(0xFFF2B01E);
      icon = Icons.workspace_premium;
    } else if (status == 'pending') {
      title = '黄V申请审核中';
      desc = '站长看到会尽快处理，耐心等一下';
      tint = AppColors.accentPurple;
      icon = Icons.hourglass_top_rounded;
    } else if (status == 'rejected') {
      title = '上次申请未通过';
      desc = enough ? '条件已满足，可以再申请一次' : '继续积累内容，粉丝满 200 再来';
      tint = AppColors.textHint;
      icon = Icons.info_outline_rounded;
    } else {
      title = '黄V资深创作者';
      desc = enough ? '条件已满足，点右边提交申请' : '粉丝满 200 可申请，你现在 $followers/200';
      tint = AppColors.primary;
      icon = Icons.workspace_premium_outlined;
    }

    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      radius: 18,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: tint.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 20, color: tint),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (approved) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified,
                          size: 14, color: Color(0xFFF2B01E)),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  desc,
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textHint),
                ),
              ],
            ),
          ),
          if (!approved && status != 'pending')
            TextButton(
              onPressed: (_busy || !enough) ? null : _apply,
              style: TextButton.styleFrom(
                backgroundColor:
                    enough ? AppColors.primary : AppColors.primaryLight,
                foregroundColor: enough ? Colors.white : AppColors.textHint,
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                _busy ? '提交中' : '申请',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
            ),
        ],
      ),
    );
  }
}

/// 一组功能入口：小标题 + 一张卡片，条目之间用细线分隔
class _EntryGroup extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _EntryGroup({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 6, bottom: 7),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                letterSpacing: 1.6,
                fontWeight: FontWeight.w600,
                color: AppColors.textHint,
              ),
            ),
          ),
          SoftCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            radius: 18,
            child: Column(
              children: [
                for (var i = 0; i < children.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      thickness: 0.6,
                      indent: 54,
                      endIndent: 18,
                      color: AppColors.divider,
                    ),
                  children[i],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool danger;

  const _Entry({
    required this.icon,
    required this.title,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger ? const Color(0xFFD9534F) : Theme.of(context).colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, size: 19, color: danger ? color : AppColors.primarySoft),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 14, color: color),
              ),
            ),
            if (trailing != null)
              Text(
                trailing!,
                style: const TextStyle(fontSize: 12, color: AppColors.textHint),
              ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right, size: 18, color: AppColors.textHint),
          ],
        ),
      ),
    );
  }
}

/// 头图里的一个数据格
class _HeaderStat extends StatelessWidget {
  const _HeaderStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          value,
          style: const TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: Colors.white.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }
}

/// 头图下方三枚功能卡
class _ToolCard extends StatelessWidget {
  const _ToolCard({
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(11, 11, 11, 11),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: AppSpacing.cardShadow,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 19, color: Theme.of(context).colorScheme.onSurfaceVariant),
              const SizedBox(height: 8),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 10.5, color: AppColors.textHint),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 双列瀑布里的一张作品卡
class _WorkTile extends StatelessWidget {
  const _WorkTile({
    required this.image,
    required this.label,
    required this.badge,
    required this.onTap,
    this.isVideo = false,
  });

  final String? image;
  final String label;
  final String badge;
  final bool isVideo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image == null || image!.isEmpty)
              Container(color: AppColors.primaryLight)
            else
              AppImage(path: image),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xAA000000)],
                  stops: [0.55, 1],
                ),
              ),
            ),
            if (isVideo)
              const Positioned(
                top: 7,
                right: 7,
                child: Icon(Icons.play_circle_fill,
                    size: 18, color: Colors.white70),
              ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 7,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Icon(Icons.favorite, size: 10, color: Colors.white70),
                  const SizedBox(width: 3),
                  Text(
                    badge,
                    style: const TextStyle(color: Colors.white, fontSize: 10.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
