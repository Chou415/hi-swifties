import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../data/social_api.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../widgets/app_image.dart';
import 'auth_page.dart';
import 'chat_page.dart';

/// 找人：输入 Swiftie 号或昵称，关注 / 私信对方。
/// 位置：关注页右上角「找人」入口。
class FindUserPage extends StatefulWidget {
  const FindUserPage({super.key});

  @override
  State<FindUserPage> createState() => _FindUserPageState();
}

class _FindUserPageState extends State<FindUserPage> {
  final TextEditingController _input = TextEditingController();
  Timer? _debounce;

  List<UserCard> _results = const [];
  bool _searching = false;
  bool _searched = false;
  String? _error;
  String _mySid = '';

  bool get _loggedIn => (ApiClient.instance.token ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadMySid();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _loadMySid() async {
    if (!_loggedIn) return;
    try {
      final data = await ApiClient.instance.get('/auth/me');
      final user = data is Map ? data['user'] : null;
      final sid = user is Map ? user['sid']?.toString() ?? '' : '';
      if (mounted && sid.isNotEmpty) setState(() => _mySid = sid);
    } catch (_) {
      // 拿不到就不显示，不影响搜人
    }
  }

  void _onChanged(String v) {
    _debounce?.cancel();
    if (v.trim().isEmpty) {
      setState(() {
        _results = const [];
        _searched = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(v));
  }

  Future<void> _search(String q) async {
    final query = q.trim();
    if (query.isEmpty) return;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final list = await SocialApi.searchUsers(query);
      if (!mounted) return;
      setState(() {
        _results = list;
        _searching = false;
        _searched = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _searching = false;
        _searched = true;
        _error = e is ApiException ? e.message : '搜不到，检查一下网络';
      });
    }
  }

  Future<void> _toggleFollow(UserCard u) async {
    final provider = ListenableProvider.of(context);
    final nowFollowing = await provider.follow.toggle(
      authorId: u.id,
      authorName: u.nickname,
    );
    if (!mounted) return;
    setState(() {
      _results = _results
          .map((e) => e.id == u.id
              ? UserCard(
                  id: e.id,
                  sid: e.sid,
                  nickname: e.nickname,
                  bio: e.bio,
                  avatar: e.avatar,
                  creator: e.creator,
                  following: nowFollowing,
                  isSelf: e.isSelf,
                  followers: e.followers,
                )
              : e)
          .toList();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(nowFollowing ? '已关注 ${u.nickname}' : '已取消关注'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _openChat(UserCard u) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ChatPage(
        peerId: u.id,
        peerName: u.nickname,
        peerAvatar: u.avatar,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('找人')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _myIdCard(),
          const SizedBox(height: 14),
          _searchField(),
          const SizedBox(height: 18),
          if (_searching)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (_error != null)
            _hint(Icons.cloud_off_rounded, '搜索失败', _error!)
          else if (_searched && _results.isEmpty)
            _hint(Icons.person_search_rounded, '没有找到这个人',
                '核对一下 Swiftie 号，或者试试昵称关键词')
          else if (!_searched)
            _hint(Icons.tag_rounded, '按 Swiftie 号找人',
                '每个人都有一个 8 位数字号，在「我的」页面就能看到')
          else
            for (final u in _results) _resultTile(u),
        ],
      ),
    );
  }

  Widget _myIdCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFEDEF), Color(0xFFFDE7F0)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '我的 Swiftie 号',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textHint),
                ),
                const SizedBox(height: 4),
                Text(
                  !_loggedIn
                      ? '登录后生成'
                      : (_mySid.isEmpty ? '获取中…' : _mySid),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                const Text(
                  '把号发给朋友，对方就能搜到你',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textHint),
                ),
              ],
            ),
          ),
          if (!_loggedIn)
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const AuthPage()),
              ),
              child: const Text('去登录'),
            )
          else
            IconButton(
              tooltip: '复制',
              onPressed: _mySid.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(text: _mySid));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Swiftie 号已复制'),
                          duration: Duration(seconds: 1),
                        ),
                      );
                    },
              icon: Icon(Icons.copy_rounded,
                  size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  Widget _searchField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 20, color: AppColors.textHint),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _input,
              autofocus: true,
              onChanged: _onChanged,
              onSubmitted: _search,
              textInputAction: TextInputAction.search,
              keyboardType: TextInputType.text,
              style: TextStyle(fontSize: 14.5, color: Theme.of(context).colorScheme.onSurface),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 13),
                border: InputBorder.none,
                hintText: 'Swiftie 号 / 昵称',
                hintStyle: TextStyle(fontSize: 14.5, color: AppColors.textHint),
              ),
            ),
          ),
          if (_input.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                _input.clear();
                _onChanged('');
              },
              child: const Icon(Icons.cancel,
                  size: 17, color: Color(0xFFD9C7CB)),
            ),
        ],
      ),
    );
  }

  Widget _resultTile(UserCard u) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Theme.of(context).dividerColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          ClipOval(
            child: u.avatar.isEmpty
                ? Container(
                    width: 46,
                    height: 46,
                    color: AppColors.primaryLight,
                    child: const Icon(Icons.person,
                        size: 24, color: AppColors.primary),
                  )
                : AppImage(path: u.avatar, width: 46, height: 46),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        u.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (u.creator) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified,
                          size: 13, color: Color(0xFFF2B01E)),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Swiftie 号 ${u.sid} · ${u.followers} 粉丝',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textHint),
                ),
              ],
            ),
          ),
          if (u.isSelf)
            const Padding(
              padding: EdgeInsets.only(left: 6),
              child: Text('这是你',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textHint)),
            )
          else ...[
            _FollowButton(following: u.following, onTap: () => _toggleFollow(u)),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => _openChat(u),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Text(
                  '私信',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _hint(IconData icon, String title, String sub) {
    return Padding(
      padding: const EdgeInsets.only(top: 48),
      child: Column(
        children: [
          Icon(icon, size: 44, color: AppColors.primarySoft),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            sub,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }
}

class _FollowButton extends StatelessWidget {
  const _FollowButton({required this.following, required this.onTap});

  final bool following;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: following ? AppColors.card(context) : AppColors.card(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: following ? const Color(0xFFEADFE1) : AppColors.primary,
          ),
        ),
        child: Text(
          following ? '已关注' : '关注',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: following ? AppColors.textHint : AppColors.primary,
          ),
        ),
      ),
    );
  }
}
