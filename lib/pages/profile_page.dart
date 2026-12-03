import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../app_version.dart';
import '../data/auth_api.dart';
import '../data/auth_store.dart';
import '../data/favorite_store.dart';
import '../data/local_record_store.dart';
import '../main.dart';
import '../models/post.dart';
import '../models/video_item.dart';
import '../services/app_update.dart';
import '../theme/app_colors.dart';
import '../widgets/app_image.dart';
import '../widgets/ui_kit.dart';
import '../widgets/update_sheet.dart';
import 'auth_page.dart';
import 'badges_page.dart';
import 'edit_profile_page.dart';
import 'faq_page.dart';
import 'favorites_page.dart';
import 'guess_song_page.dart';
import 'manage_manuscripts_page.dart';
import 'points_page.dart';
import 'post_detail_page.dart';
import 'release_admin_page.dart';
import 'records_page.dart';
import 'search_page.dart';
import 'stats_page.dart';
import 'video_feed_page.dart';

/// 我的 · 设计版个人主页
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  Future<void> _open(Widget page) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    if (mounted) setState(() {});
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
          email: account?.email ?? remote?.email,
        ),
      ),
    );
    if (changed == true && mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final provider = ListenableProvider.of(context);
    final store = provider.store as FavoriteStore;
    final records = provider.records as LocalRecordStore;
    final auth = provider.auth;
    final user = provider.user;
    final account = auth.currentAccount;
    final remote = auth.remoteUser;
    final favorites = store.favorites;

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

    return Scaffold(
      backgroundColor: AppColors.pageBg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.only(bottom: kIsWeb ? 172 : 110),
          children: [
            // 标题栏
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: Row(
                children: [
                  const Text(
                    '我的',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  RefreshGhostButton(
                    onRefresh: () async {
                      await auth.refreshRemoteUser();
                      if (mounted) setState(() {});
                    },
                  ),
                  const SizedBox(width: 9),
                  CircleGhostButton(
                    icon: Icons.search,
                    onTap: () => _open(const SearchPage()),
                  ),
                  const SizedBox(width: 9),
                  CircleGhostButton(
                    icon: Icons.notifications_none,
                    onTap: () => _open(const BadgesPage()),
                  ),
                  const SizedBox(width: 9),
                  CircleGhostButton(
                    icon: Icons.menu,
                    onTap: () => _moreSheet(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            // 头像 + 名字 + 编辑
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Row(
                children: [
                  ClipOval(
                    child: avatarPath.isEmpty
                        ? Container(
                            width: 68,
                            height: 68,
                            color: AppColors.primaryLight,
                            child: const Icon(Icons.person,
                                color: AppColors.primary, size: 30),
                          )
                        : AppImage(path: avatarPath, width: 68, height: 68),
                  ),
                  const SizedBox(width: 14),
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
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            Icon(
                              Icons.verified,
                              size: 15,
                              color: (remote?.creator ?? false)
                                  ? const Color(0xFFF2B01E)
                                  : const Color(0xFF4C9AFF),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '@${(account?.email ?? remote?.email ?? 'swiftie').split('@').first}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textHint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  CircleGhostButton(
                    icon: Icons.edit_outlined,
                    onTap: (account == null && remote == null) ? null : _editProfile,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // 信息行
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _InfoLine(icon: Icons.chat_bubble_outline, text: bio),
                  const SizedBox(height: 8),
                  _InfoLine(
                    icon: Icons.camera_alt_outlined,
                    text: 'Swiftie · 2006 – 2026',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // 数据条
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SoftCard(
                padding: const EdgeInsets.symmetric(vertical: 14),
                radius: 18,
                child: Row(
                  children: [
                    _StatCell(
                      value: '${myPosts.length + myVideos.length}',
                      label: '帖子',
                      onTap: () {},
                    ),
                    _divider(),
                    _StatCell(
                      value:
                          '${remote?.followers ?? provider.follow.followers.length}',
                      label: '粉丝',
                      onTap: () {},
                    ),
                    _divider(),
                    _StatCell(
                      value: '${provider.follow.follows.length}',
                      label: '关注',
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            // 黄V资深创作者
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _CreatorCard(auth: auth, remote: remote),
            ),
            const SizedBox(height: 16),
            // 媒体格子
            if (myMedia.isNotEmpty) ...[
              SizedBox(
                height: 108,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: myMedia.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    final m = myMedia[i];
                    if (m is Post) {
                      return GestureDetector(
                        onTap: () => _open(PostDetailPage(post: m)),
                        child: _MediaTile(
                          image: m.images.isNotEmpty ? m.images.first : null,
                          label: m.tag ?? '帖子',
                        ),
                      );
                    }
                    final v = m as VideoItem;
                    return GestureDetector(
                      onTap: () => _open(VideoFeedPage(
                        videos: provider.videos.items,
                        initialIndex: provider.videos.items.indexOf(v),
                      )),
                      child: _MediaTile(image: v.coverAsset, label: v.type.label),
                    );
                  },
                ),
              ),
              const SizedBox(height: 18),
            ],
            // 功能入口 · 按用途分组，别一屏堆一长条
            _EntryGroup(
              title: '创作',
              children: [
                _Entry(
                  icon: Icons.folder_outlined,
                  title: '稿件管理',
                  trailing: '草稿 · 已发布',
                  onTap: () => _open(const ManageManuscriptsPage()),
                ),
                _Entry(
                  icon: Icons.bar_chart,
                  title: '流量数据',
                  trailing: '${user.totalViews} 次浏览',
                  onTap: () => _open(const StatsPage()),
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
                  onTap: () => _open(const FavoritesPage()),
                ),
                _Entry(
                  icon: Icons.history,
                  title: '浏览历史',
                  trailing: '${records.historyRecords.length}',
                  onTap: () => _open(const HistoryPage()),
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
                  onTap: () => _open(const PointsPage()),
                ),
                _Entry(
                  icon: Icons.emoji_events_outlined,
                  title: '成就徽章墙',
                  onTap: () => _open(const BadgesPage()),
                ),
                _Entry(
                  icon: Icons.music_note_outlined,
                  title: '听前奏猜歌',
                  trailing: '10 首 · 敢来吗',
                  onTap: () => _open(const GuessSongPage()),
                ),
              ],
            ),
            _EntryGroup(
              title: '设置与帮助',
              children: [
                _Entry(
                  icon: Icons.system_update_alt_rounded,
                  title: '检查更新',
                  trailing: 'v$kAppVersion',
                  onTap: _checkUpdate,
                  onLongPress: () => _open(const ReleaseAdminPage()),
                ),
                _Entry(
                  icon: Icons.help_outline_rounded,
                  title: '常见问题',
                  trailing: '图文不显示、帖子丢了看这里',
                  onTap: () => _open(const FaqPage()),
                ),
                _Entry(
                  icon: Icons.logout,
                  title: '退出登录',
                  danger: true,
                  onTap: () async {
                    await auth.logout();
                    if (!context.mounted) return;
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const AuthPage()),
                    );
                  },
                ),
              ],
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

  /// 手动检查更新：有新版本弹下载弹窗，没有就给个「已是最新」的提示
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

  void _moreSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE6DADA),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 14),
            _Entry(
              icon: Icons.history,
              title: '浏览历史',
              onTap: () {
                Navigator.pop(context);
                _open(const HistoryPage());
              },
            ),
            _Entry(
              icon: Icons.headphones_outlined,
              title: '听歌记录',
              onTap: () {
                Navigator.pop(context);
                _open(const ListenRecordsPage());
              },
            ),
            _Entry(
              icon: Icons.card_giftcard_outlined,
              title: '心愿单周边',
              onTap: () {
                Navigator.pop(context);
                _open(const WishlistPage());
              },
            ),
            const SizedBox(height: 10),
          ],
        ),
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
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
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
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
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
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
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
    final color = danger ? const Color(0xFFD9534F) : AppColors.textSecondary;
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
