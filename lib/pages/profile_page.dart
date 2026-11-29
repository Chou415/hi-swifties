import 'package:flutter/material.dart';

import '../data/favorite_store.dart';
import '../data/local_record_store.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../widgets/app_image.dart';
import 'auth_page.dart';
import 'badges_page.dart';
import 'edit_profile_page.dart';
import 'favorites_page.dart';
import 'points_page.dart';
import 'records_page.dart';
import 'stats_page.dart';

/// 我的 · 个人中心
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
          initialAvatar:
              user.avatarPath.isNotEmpty ? user.avatarPath : (remote?.avatar ?? ''),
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
    final avatarPath =
        user.avatarPath.isNotEmpty ? user.avatarPath : (remote?.avatar ?? '');
    final bio = user.bio.isNotEmpty
        ? user.bio
        : (remote?.bio ?? (account == null ? '登录后同步收藏与记录' : '还没写简介，点右上角编辑一下'));

    return Scaffold(
      appBar: AppBar(title: const Text('我的')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          // 个人信息区
          InkWell(
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            onTap: (account == null && remote == null) ? null : _editProfile,
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.paddingCard),
              decoration: BoxDecoration(
                color: Theme.of(context).cardTheme.color,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                boxShadow: AppSpacing.cardShadow,
              ),
              child: Row(
                children: [
                  ClipOval(
                    child: avatarPath.isEmpty
                        ? Container(
                            width: 56,
                            height: 56,
                            color: Theme.of(context).colorScheme.primaryContainer,
                            child: Icon(
                              Icons.person,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          )
                        : AppImage(
                            path: avatarPath,
                            width: 56,
                            height: 56,
                          ),
                  ),
                  const SizedBox(width: AppSpacing.gapSmall),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                nickname,
                                style: AppTextStyles.titleCardStyle(context),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                'Lv.${user.level}',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          bio,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.captionStyle(context),
                        ),
                        if (account != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            account.email,
                            style: AppTextStyles.captionStyle(context),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (account != null)
                    Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.gapSmall),
          // 三项数据
          Row(
            children: [
              _StatTile(
                value: '${user.points}',
                label: '积分',
                onTap: () => _open(const PointsPage()),
              ),
              const SizedBox(width: AppSpacing.gapSmall),
              _StatTile(
                value: '${favorites.length}',
                label: '收藏',
                onTap: () => _open(const FavoritesPage()),
              ),
              const SizedBox(width: AppSpacing.gapSmall),
              _StatTile(
                value: '${user.totalViews}',
                label: '浏览',
                onTap: () => _open(const StatsPage()),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.gapCard),
          // 功能入口列表
          Container(
            decoration: BoxDecoration(
              color: Theme.of(context).cardTheme.color,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              boxShadow: AppSpacing.cardShadow,
            ),
            child: Column(
              children: [
                _ProfileEntry(
                  icon: Icons.person_outline,
                  title: '编辑个人资料',
                  onTap: (account == null && remote == null) ? null : _editProfile,
                ),
                _ProfileEntry(
                  icon: Icons.bolt_outlined,
                  title: '积分中心（${user.points} 分 · Lv.${user.level}）',
                  onTap: () => _open(const PointsPage()),
                ),
                _ProfileEntry(
                  icon: Icons.emoji_events_outlined,
                  title: '成就徽章墙',
                  onTap: () => _open(const BadgesPage()),
                ),
                _ProfileEntry(
                  icon: Icons.bar_chart,
                  title: '流量数据（累计 ${user.totalViews} 次浏览）',
                  onTap: () => _open(const StatsPage()),
                ),
                _ProfileEntry(
                  icon: Icons.bookmark_outline,
                  title: '我的收藏（${favorites.length}）',
                  onTap: () => _open(const FavoritesPage()),
                ),
                _ProfileEntry(
                  icon: Icons.history,
                  title: '浏览历史（${records.historyRecords.length}）',
                  onTap: () => _open(const HistoryPage()),
                ),
                _ProfileEntry(
                  icon: Icons.headphones_outlined,
                  title: '听歌记录（${records.listenRecords.length}）',
                  onTap: () => _open(const ListenRecordsPage()),
                ),
                _ProfileEntry(
                  icon: Icons.card_giftcard_outlined,
                  title: '心愿单周边（${records.wishlist.length}）',
                  onTap: () => _open(const WishlistPage()),
                ),
                _ProfileEntry(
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
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String value;
  final String label;
  final VoidCallback onTap;

  const _StatTile({
    required this.value,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: Theme.of(context).cardTheme.color,
            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            boxShadow: AppSpacing.cardShadow,
          ),
          child: Column(
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 2),
              Text(label, style: AppTextStyles.captionStyle(context)),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileEntry extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback? onTap;
  final bool danger;

  const _ProfileEntry({
    required this.icon,
    required this.title,
    this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.outline;
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(
        title,
        style: AppTextStyles.bodyStyle(context).copyWith(
          color: danger ? color : null,
        ),
      ),
      trailing: Icon(Icons.chevron_right, color: color),
      onTap: onTap,
    );
  }
}
