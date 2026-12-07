import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../utils/time_text.dart';
import 'chat_page.dart';
import 'user_profile_page.dart';

/// 消息通知：关注、私信、新作品。
/// 之前首页那个铃铛误接到了「资讯」页，所以点开永远是空的，这里补上真正的通知页。
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!ApiClient.instance.online) {
      setState(() {
        _loading = false;
        _error = '还没有连接服务器，通知要联网才能看';
      });
      return;
    }
    try {
      final data = await ApiClient.instance.get('/api/notifications');
      final raw = (data['items'] as List?) ?? const [];
      final items = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (!mounted) return;
      setState(() {
        _items = items;
        _loading = false;
        _error = null;
      });
      // 打开就算已读，避免铃铛一直挂着红点
      if (items.any((e) => e['read'] != true)) {
        ApiClient.instance.post('/api/notifications/read', {}).catchError((_) => <String, dynamic>{});
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '通知加载失败，检查下网络再试：$e';
      });
    }
  }

  IconData _iconOf(String type) {
    switch (type) {
      case 'dm':
        return Icons.chat_bubble_outline;
      case 'new_follower':
        return Icons.person_add_alt_1;
      case 'new_video':
        return Icons.play_circle_outline;
      default:
        return Icons.notifications_none;
    }
  }

  String _nameFromText(String text) =>
      text.replaceAll(' 关注了你', '').replaceAll(' 给你发了私信', '').trim();

  Future<void> _open(Map<String, dynamic> item) async {
    final payload = (item['payload'] is Map)
        ? Map<String, dynamic>.from(item['payload'] as Map)
        : <String, dynamic>{};
    final type = '${item['type'] ?? ''}';
    final text = '${item['text'] ?? ''}';

    if (type == 'dm') {
      final peerId = '${payload['from'] ?? ''}';
      if (peerId.isEmpty) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatPage(peerId: peerId, peerName: _nameFromText(text)),
      ));
      return;
    }
    if (type == 'new_follower') {
      final followerId = '${payload['followerId'] ?? ''}';
      if (followerId.isEmpty) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => UserProfilePage(
          authorId: followerId,
          authorName: _nameFromText(text),
        ),
      ));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('去视频页看这条新作品吧')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('消息')),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center,
                            style: AppTextStyles.captionStyle(context)),
                        const SizedBox(height: 12),
                        TextButton(onPressed: _load, child: const Text('重新加载')),
                      ],
                    ),
                  ),
                )
              : _items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.notifications_none,
                                size: 48, color: Theme.of(context).colorScheme.outline),
                            const SizedBox(height: 12),
                            Text(
                              '还没有通知\n有人关注你、给你发私信，或关注的人发新作品时会出现在这里',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.captionStyle(context),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.paddingPage),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final item = _items[i];
                          final unread = item['read'] != true;
                          return Material(
                            color: AppColors.card(context),
                            borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                              onTap: () => _open(item),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: AppColors.primaryLight,
                                      child: Icon(_iconOf('${item['type'] ?? ''}'),
                                          size: 17, color: AppColors.primary),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('${item['text'] ?? ''}',
                                              style: AppTextStyles.bodyStyle(context),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis),
                                          const SizedBox(height: 3),
                                          Text(
                                            relativeTime(parseTime(item['createdAt'])),
                                            style: AppTextStyles.captionStyle(context),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (unread)
                                      Container(
                                        width: 7,
                                        height: 7,
                                        margin: const EdgeInsets.only(left: 8),
                                        decoration: const BoxDecoration(
                                          color: AppColors.primary,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
