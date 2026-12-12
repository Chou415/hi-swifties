import 'package:flutter/material.dart';

import '../data/guess_api.dart';
import '../theme/app_colors.dart';

/// PK 排行榜：只收过关局，按用时升序；同用时正确数高者在前。
class GuessLeaderboardPage extends StatefulWidget {
  const GuessLeaderboardPage({super.key});

  @override
  State<GuessLeaderboardPage> createState() => _GuessLeaderboardPageState();
}

class _GuessLeaderboardPageState extends State<GuessLeaderboardPage> {
  String _period = 'week';
  GuessBoard? _board;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final b = await GuessApi.board(period: _period);
    if (!mounted) return;
    setState(() {
      _board = b;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('PK 排行榜'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        actions: [
          IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Row(
                children: [
                  _tab('本周', 'week'),
                  const SizedBox(width: 8),
                  _tab('总榜', 'all'),
                  const Spacer(),
                  Text('过关局 · 用时越短越前', style: TextStyle(fontSize: 10.5, color: AppColors.textHint)),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _board == null || _board!.rows.isEmpty
                          ? ListView(
                              padding: const EdgeInsets.all(28),
                              children: [
                                const Icon(Icons.leaderboard_outlined, size: 46, color: AppColors.textHint),
                                const SizedBox(height: 12),
                                const Text('榜单还没人', textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 6),
                                const Text('先去闯一关，过关成绩会自动上墙；登录后才会进全服榜。',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontSize: 13, color: AppColors.textHint, height: 1.6)),
                              ],
                            )
                          : ListView(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                              children: [
                                _myCard(),
                                const SizedBox(height: 10),
                                ..._board!.rows.map(_row),
                                const SizedBox(height: 12),
                                const Text(
                                  '规则：3 题至少答对 2 题才算有效；先按用时升序，再按正确数降序。重玩只保留最好成绩。',
                                  style: TextStyle(fontSize: 10.5, color: AppColors.textHint, height: 1.6),
                                ),
                              ],
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(String text, String value) {
    final on = _period == value;
    return GestureDetector(
      onTap: () {
        if (_period == value) return;
        setState(() => _period = value);
        _load();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: on ? AppColors.primary : AppColors.card(context),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: on ? AppColors.primary : AppColors.divider),
        ),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
            color: on ? Colors.white : Theme.of(context).colorScheme.onSurface)),
      ),
    );
  }

  Widget _myCard() {
    final me = _board?.me;
    if (me == null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(14)),
        child: const Text('登录后，你的过关用时才会进全服榜。',
            style: TextStyle(fontSize: 12, color: AppColors.primary)),
      );
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFE5636E), Color(0xFFF2A2AE)]),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text('#${me.rank}', style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('我的最好成绩', style: const TextStyle(color: Colors.white70, fontSize: 10.5)),
                Text('${me.era.isEmpty ? 'Era' : me.era} · ${_fmt(me.timeSec)} · 答对 ${me.correct}',
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          Text('Lv.${me.level}', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _row(GuessBoardRow r) {
    final mine = r.me;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? AppColors.primaryLight : AppColors.card(context),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: mine ? AppColors.primary.withValues(alpha: .35) : AppColors.divider),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 30,
            child: Text(
              r.rank <= 3 ? ['🥇', '🥈', '🥉'][r.rank - 1] : '${r.rank}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.primaryLight,
            backgroundImage: r.avatar.isEmpty ? null : NetworkImage(r.avatar),
            child: r.avatar.isEmpty
                ? Text(r.name.isEmpty ? 'S' : r.name.characters.first, style: const TextStyle(fontSize: 11, color: AppColors.primary))
                : null,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700))),
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(6)),
                      child: Text('Lv.${r.level}', style: const TextStyle(fontSize: 8.5, color: AppColors.primary, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                Text('${r.era.isEmpty ? 'Era' : r.era} · 答对 ${r.correct}',
                    style: const TextStyle(fontSize: 9.5, color: AppColors.textHint)),
              ],
            ),
          ),
          Text(_fmt(r.timeSec), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.primary)),
        ],
      ),
    );
  }

  static String _fmt(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
