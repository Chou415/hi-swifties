import 'dart:async';

import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/auth_api.dart';
import '../data/social_api.dart';
import '../theme/app_colors.dart';
import '../widgets/app_image.dart';
import 'auth_page.dart';

/// 私信会话页：和某位 Swiftie 一对一聊天。
/// 没有 WebSocket 依赖，靠 4 秒轮询拉新消息，省电也够用。
class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.peerId,
    required this.peerName,
    this.peerAvatar = '',
  });

  final String peerId;
  final String peerName;
  final String peerAvatar;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  final List<DmMessage> _messages = [];

  Timer? _timer;
  bool _loading = true;
  bool _sending = false;
  String? _error;

  bool get _loggedIn => (ApiClient.instance.token ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    if (_loggedIn) {
      _load(scrollToBottom: true);
      _timer = Timer.periodic(const Duration(seconds: 4), (_) => _load());
    } else {
      _loading = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool scrollToBottom = false}) async {
    try {
      final list = await SocialApi.messages(widget.peerId);
      if (!mounted) return;
      final atBottom = !_scroll.hasClients ||
          _scroll.position.pixels >= _scroll.position.maxScrollExtent - 40;
      final grew = list.length != _messages.length;
      setState(() {
        _messages
          ..clear()
          ..addAll(list);
        _loading = false;
        _error = null;
      });
      if (scrollToBottom || (grew && atBottom)) _jumpToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.message : '连接不上服务器';
      });
    }
  }

  void _jumpToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final msg = await SocialApi.send(widget.peerId, text);
      if (!mounted) return;
      _input.clear();
      setState(() {
        _messages.add(msg);
        _sending = false;
      });
      _jumpToBottom();
    } catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is ApiException ? e.message : '发送失败，检查一下网络')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            _Avatar(path: widget.peerAvatar, size: 30),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                widget.peerName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      ),
      body: _loggedIn ? _buildChat(bottomInset) : _buildLoginHint(),
    );
  }

  Widget _buildChat(double bottomInset) {
    return Column(
      children: [
        Expanded(
          child: _loading
              ? const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.waving_hand_outlined,
                                size: 38, color: AppColors.primarySoft),
                            const SizedBox(height: 12),
                            Text(
                              '和 ${widget.peerName} 打个招呼吧',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _error ?? '说说你最喜欢的一场巡演、一句歌词',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  fontSize: 12.5, color: AppColors.textHint),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 18),
                      itemCount: _messages.length,
                      itemBuilder: (context, i) {
                        final m = _messages[i];
                        final prev = i == 0 ? null : _messages[i - 1];
                        final showTime = prev == null ||
                            m.at.difference(prev.at).inMinutes >= 6;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (showTime)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  _timeLabel(m.at),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      fontSize: 11, color: AppColors.textHint),
                                ),
                              ),
                            _Bubble(
                              text: m.text,
                              mine: m.mine,
                              avatar: widget.peerAvatar,
                            ),
                          ],
                        );
                      },
                    ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + bottomInset),
          decoration: BoxDecoration(
            color: AppColors.card(context),
            border: Border(
              top: BorderSide(
                color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
              ),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40, maxHeight: 120),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7F1F2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: TextField(
                    controller: _input,
                    maxLines: null,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    style: TextStyle(
                        fontSize: 14.5, color: Theme.of(context).colorScheme.onSurface),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: '发消息…',
                      hintStyle:
                          TextStyle(fontSize: 14.5, color: AppColors.textHint),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _send,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _sending ? AppColors.primarySoft : AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.arrow_upward_rounded,
                      color: Colors.white, size: 20),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLoginHint() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.lock_outline_rounded,
                size: 40, color: AppColors.primarySoft),
            const SizedBox(height: 12),
            Text(
              '登录后才能私信',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '私信只在登录账号之间同步，别人看不到你的对话',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: AppColors.textHint),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22)),
              ),
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const AuthPage()),
              ),
              child: const Text('去登录'),
            ),
          ],
        ),
      ),
    );
  }

  String _timeLabel(DateTime t) {
    final now = DateTime.now();
    final sameDay = now.year == t.year && now.month == t.month && now.day == t.day;
    final hm =
        '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    if (sameDay) return hm;
    return '${t.month}/${t.day} $hm';
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.mine, required this.avatar});

  final String text;
  final bool mine;
  final String avatar;

  @override
  Widget build(BuildContext context) {
    final bubble = Container(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.68,
      ),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
      decoration: BoxDecoration(
        color: mine ? AppColors.primary : AppColors.card(context),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(16),
          topRight: const Radius.circular(16),
          bottomLeft: Radius.circular(mine ? 16 : 4),
          bottomRight: Radius.circular(mine ? 4 : 16),
        ),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 14.5,
          height: 1.4,
          color: mine ? Colors.white : Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );

    return Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!mine) ...[
          _Avatar(path: avatar, size: 30),
          const SizedBox(width: 8),
        ],
        Flexible(child: bubble),
        if (mine) const SizedBox(width: 6),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.path, required this.size});

  final String path;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = path.trim();
    if (p.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          color: AppColors.primaryLight,
          shape: BoxShape.circle,
        ),
        child: Icon(Icons.person, size: size * 0.55, color: AppColors.primary),
      );
    }
    return ClipOval(child: AppImage(path: p, width: size, height: size));
  }
}
