import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../data/guess_api.dart';
import '../data/guess_bank.dart';
import '../data/guess_progress.dart';
import '../services/native_bridge.dart';
import '../theme/app_colors.dart';
import 'guess_cards_page.dart';
import 'guess_leaderboard_page.dart';

/// 听前奏猜歌 2.0：12 Era 题库、三档闯关、等级、用时 PK、Era 卡抽卡。
class GuessSongPage extends StatefulWidget {
  const GuessSongPage({super.key});

  @override
  State<GuessSongPage> createState() => _GuessSongPageState();
}

class _GuessSongPageState extends State<GuessSongPage> {
  GuessProgress? _p;
  bool _loading = true;

  GuessEra? _era;
  GuessStage? _stage;
  List<GuessSong> _queue = [];
  List<String> _options = [];
  int _index = 0;
  int _correct = 0;
  int _elapsed = 0;
  bool _answered = false;
  String? _picked;
  bool _playing = false;
  bool _finished = false;
  bool _passed = false;
  int _levelBefore = 1;

  WebViewController? _web;
  Timer? _clipTimer;
  Timer? _tickTimer;
  Timer? _secondTimer;
  DateTime? _startedAt;
  int _left = 0;
  final GlobalKey _cardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _clipTimer?.cancel();
    _tickTimer?.cancel();
    _secondTimer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final p = await GuessProgress.load();
    if (!mounted) return;
    setState(() {
      _p = p;
      _loading = false;
    });
  }

  void _backToHub() {
    _stopClip();
    _secondTimer?.cancel();
    setState(() {
      _era = null;
      _stage = null;
      _queue = [];
      _finished = false;
    });
  }

  void _startStage(GuessEra era, GuessStage stage) {
    final p = _p;
    if (p == null || !p.isStageUnlocked(era, stage)) return;
    _stopClip();
    _levelBefore = p.level;
    final core = era.songsOf(stage);
    final extra = era.songs.where((s) => s.stage != stage).toList()..shuffle(Random());
    final queue = <GuessSong>[...core, ...extra.take(max(0, stage.questions - core.length))]
      ..shuffle(Random());
    setState(() {
      _era = era;
      _stage = stage;
      _queue = queue.take(stage.questions).toList();
      _index = 0;
      _correct = 0;
      _elapsed = 0;
      _answered = false;
      _picked = null;
      _finished = false;
      _playing = false;
      _startedAt = DateTime.now();
    });
    setState(_prepareQuestion);
    _secondTimer?.cancel();
    _secondTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _finished || _startedAt == null) return;
      setState(() => _elapsed = DateTime.now().difference(_startedAt!).inSeconds);
    });
  }

  void _prepareQuestion() {
    _clipTimer?.cancel();
    _tickTimer?.cancel();
    _web = null;
    _playing = false;
    _left = 0;
    _answered = false;
    _picked = null;
    if (_queue.isEmpty) return;
    final current = _queue[_index];
    final pool = (_era?.songs ?? const <GuessSong>[])
        .map((s) => s.title)
        .where((t) => t != current.title)
        .toList()
      ..shuffle(Random());
    _options = [current.title, ...pool.take(3)]..shuffle(Random());
  }

  GuessSong get _current => _queue[_index];

  void _playClip() {
    if (_playing || _answered) return;
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('网页版听不了，用手机 App 玩更稳')),
      );
      return;
    }
    final url = 'https://player.bilibili.com/player.html'
        '?bvid=${_current.bvid}&page=1&high_quality=1&danmaku=0'
        '&autoplay=1&as_wide=1&t=${_current.startSec}';
    final controller = WebViewController();
    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => _unlockAudio(controller),
      ))
      ..loadRequest(Uri.parse(url));
    if (defaultTargetPlatform == TargetPlatform.android) {
      (controller.platform as AndroidWebViewController)
          .setMediaPlaybackRequiresUserGesture(false);
    }
    setState(() {
      _web = controller;
      _playing = true;
      _left = 20;
    });
    _clipTimer?.cancel();
    _clipTimer = Timer(const Duration(seconds: 20), _stopClip);
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _left = max(0, _left - 1));
      if (_left <= 0) t.cancel();
    });
  }

  void _stopClip() {
    _clipTimer?.cancel();
    _tickTimer?.cancel();
    if (_web == null && !_playing) return;
    setState(() {
      _web = null;
      _playing = false;
      _left = 0;
    });
  }

  Future<void> _unlockAudio(WebViewController controller) async {
    const js = '''
    (function () {
      function go() {
        var v = document.querySelector('video');
        if (v) { v.muted = false; if (v.play) { v.play(); } }
      }
      go(); setTimeout(go, 600); setTimeout(go, 1500);
    })();
    ''';
    try {
      await controller.runJavaScript(js);
    } catch (_) {}
  }

  void _pick(String option) {
    if (_answered) return;
    _stopClip();
    final right = option == _current.title;
    setState(() {
      _answered = true;
      _picked = option;
      if (right) _correct += 1;
    });
  }

  Future<void> _next() async {
    if (_index + 1 >= _queue.length) {
      await _finish();
      return;
    }
    setState(() {
      _index += 1;
      _prepareQuestion();
    });
  }

  Future<void> _finish() async {
    if (_finished) return;
    _stopClip();
    _secondTimer?.cancel();
    final p = _p;
    final era = _era;
    final stage = _stage;
    if (p == null || era == null || stage == null) return;
    final timeSec = max(1, DateTime.now().difference(_startedAt ?? DateTime.now()).inSeconds);
    await p.recordResult(
      era: era,
      stage: stage,
      correct: _correct,
      total: _queue.length,
      timeSec: timeSec,
    );
    GuessApi.submit(
      era: era.id,
      stage: stage.name,
      correct: _correct,
      total: _queue.length,
      timeSec: timeSec,
      level: p.level,
    );
    if (!mounted) return;
    setState(() {
      _elapsed = timeSec;
      _passed = _correct >= stage.passLine;
      _finished = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(_era == null ? '听前奏猜歌' : '${_era!.short} · ${_stage!.label}'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
        leading: _era == null
            ? null
            : IconButton(
                tooltip: '返回 Era 列表',
                onPressed: _backToHub,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
        actions: [
          IconButton(
            tooltip: 'PK 榜',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const GuessLeaderboardPage()),
            ),
            icon: const Icon(Icons.leaderboard_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: _loading || p == null
            ? const Center(child: CircularProgressIndicator())
            : _era == null
                ? _hub(p)
                : _finished
                    ? _result(p)
                    : _quiz(p),
      ),
    );
  }

  // —— Era 总览 ——
  Widget _hub(GuessProgress p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      children: [
        _levelCard(p),
        const SizedBox(height: 12),
        _pkBanner(),
        const SizedBox(height: 22),
        Row(
          children: [
            const Text('Era 闯关', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const Spacer(),
            Text('${p.completedEraCount} / ${kGuessEras.length} 全通',
                style: const TextStyle(fontSize: 11.5, color: AppColors.textHint)),
          ],
        ),
        const SizedBox(height: 10),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.12,
          ),
          itemCount: kGuessEras.length,
          itemBuilder: (_, i) => _eraTile(p, kGuessEras[i]),
        ),
      ],
    );
  }

  Widget _levelCard(GuessProgress p) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFFE5636E), Color(0xFFF2A2AE), Color(0xFFC08BD8)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: AppColors.primary.withValues(alpha: .2), blurRadius: 18, offset: const Offset(0, 8))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 54, height: 54,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), shape: BoxShape.circle),
                alignment: Alignment.center,
                child: Text('Lv.${p.level}', style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.levelTitle, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text('累计猜对 ${p.totalCorrect} 首 · ${p.completedEraCount}/${kGuessEras.length} Era',
                        style: TextStyle(color: Colors.white.withValues(alpha: .8), fontSize: 11.5)),
                  ],
                ),
              ),
              IconButton(
                tooltip: '晒等级卡',
                onPressed: () => _showLevelCard(p),
                icon: const Icon(Icons.ios_share_rounded, color: Colors.white),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: p.levelProgress,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: .22),
              valueColor: const AlwaysStoppedAnimation(Colors.white),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                p.level >= GuessProgress.levelStarts.length
                    ? '已到最高等级'
                    : '再答对 ${max(0, p.nextLevelAt - p.totalCorrect)} 首升 Lv.${p.level + 1}',
                style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 11),
              ),
              const Spacer(),
              Text('最拿手：${p.bestEraTitle}', style: TextStyle(color: Colors.white.withValues(alpha: .86), fontSize: 11)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _levelBtn('抽 Era 卡 · 剩 ${p.drawsLeft} 次', Icons.style_rounded, () => _openCards(p)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _levelBtn('晒等级卡 +3 抽', Icons.auto_awesome_rounded, () => _showLevelCard(p)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _levelBtn(String text, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .18), borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 15, color: Colors.white),
            const SizedBox(width: 5),
            Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700))),
          ],
        ),
      ),
    );
  }

  Widget _pkBanner() {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuessLeaderboardPage())),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.divider),
        ),
        child: Row(
          children: [
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(11)),
              child: const Icon(Icons.bolt_rounded, color: AppColors.primary, size: 20),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('PK 排行榜', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                  SizedBox(height: 2),
                  Text('过关局按用时排 · 同题竞速，快者在上', style: TextStyle(fontSize: 11, color: AppColors.textHint)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textHint),
          ],
        ),
      ),
    );
  }

  Widget _eraTile(GuessProgress p, GuessEra era) {
    final unlocked = p.isEraUnlocked(era);
    final done = GuessStage.values.where((s) => p.isCleared(era.id, s)).length;
    final no = kGuessEras.indexOf(era) + 1;
    return GestureDetector(
      onTap: unlocked ? () => _openEraSheet(era) : null,
      child: Container(
        decoration: BoxDecoration(
          color: era.color2,
          borderRadius: BorderRadius.circular(17),
          boxShadow: unlocked
              ? [BoxShadow(color: era.color.withValues(alpha: .22), blurRadius: 10, offset: const Offset(0, 5))]
              : null,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            fit: StackFit.expand,
            children: [
              _eraCover(era, unlocked),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: [Color(0x14000000), Color(0x8F000000), Color(0xE6000000)],
                    stops: [.32, .68, 1],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .38),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white.withValues(alpha: .3)),
                          ),
                          child: Text('ERA ${no.toString().padLeft(2, '0')}',
                              style: const TextStyle(fontSize: 7.5, fontWeight: FontWeight.w900, color: Colors.white)),
                        ),
                        const Spacer(),
                        Icon(unlocked ? era.motif : Icons.lock_outline_rounded,
                            size: 15, color: Colors.white.withValues(alpha: .9)),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      era.short,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w900, color: Colors.white, height: 1.05,
                        shadows: [Shadow(color: Color(0x99000000), blurRadius: 8, offset: Offset(0, 2))],
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      unlocked ? '${era.year} · ${era.motto}' : '${era.year} · 先通上一 Era',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 8.5, color: Colors.white.withValues(alpha: .72)),
                    ),
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        for (final s in GuessStage.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: _stageDot(p.isCleared(era.id, s), unlocked, label: s.label),
                          ),
                        const Spacer(),
                        Text(unlocked ? '$done/3' : '未解锁',
                            style: TextStyle(fontSize: 8.5, color: Colors.white.withValues(alpha: .76))),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _eraCover(GuessEra era, bool unlocked) {
    final image = Image.asset(
      era.coverAsset,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [era.color, era.color2]),
        ),
        child: Center(child: Icon(era.motif, color: Colors.white54, size: 34)),
      ),
    );
    if (unlocked) return image;
    return ColorFiltered(
      colorFilter: const ColorFilter.matrix(<double>[
        .2126, .7152, .0722, 0, 0,
        .2126, .7152, .0722, 0, 0,
        .2126, .7152, .0722, 0, 0,
        0, 0, 0, 1, 0,
      ]),
      child: Opacity(opacity: .62, child: image),
    );
  }

  Widget _stageDot(bool done, bool unlocked, {required String label}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: done
            ? Colors.white.withValues(alpha: .94)
            : Colors.white.withValues(alpha: unlocked ? .20 : .0),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white.withValues(alpha: unlocked ? .35 : .0)),
      ),
      child: Text(
        done ? '✓$label' : label,
        style: TextStyle(
          fontSize: 8,
          fontWeight: FontWeight.w700,
          color: done ? AppColors.primary : (unlocked ? Colors.white : Colors.white38),
        ),
      ),
    );
  }

  void _openEraSheet(GuessEra era) {
    final p = _p;
    if (p == null) return;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppColors.divider, borderRadius: BorderRadius.circular(2)))),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 64, height: 82,
                    child: Image.asset(era.coverAsset, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(color: era.color2,
                            child: Icon(era.motif, color: Colors.white54, size: 26))),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(era.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 2),
                      Text('${era.year} · ${era.songs.length} 首题库 · 3 关',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textHint)),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          for (final e in era.elements)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: era.color.withValues(alpha: .12),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: era.color.withValues(alpha: .3)),
                              ),
                              child: Text(e, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: era.color2)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (final s in GuessStage.values) ...[
              _stageRow(p, era, s),
              const SizedBox(height: 9),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stageRow(GuessProgress p, GuessEra era, GuessStage stage) {
    final unlocked = p.isStageUnlocked(era, stage);
    final done = p.isCleared(era.id, stage);
    final best = p.bestTimeOf(era.id, stage);
    return GestureDetector(
      onTap: unlocked
          ? () {
              Navigator.of(context).pop();
              _startStage(era, stage);
            }
          : null,
      child: Container(
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          color: AppColors.card(context),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: done ? AppColors.primary.withValues(alpha: .35) : AppColors.divider),
        ),
        child: Row(
          children: [
            Container(
              width: 34, height: 34,
              decoration: BoxDecoration(
                color: done ? AppColors.primary : AppColors.primaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                done ? Icons.check_rounded : (unlocked ? Icons.play_arrow_rounded : Icons.lock_outline_rounded),
                size: 18,
                color: done ? Colors.white : AppColors.primary,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(stage.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                      if (best != null) ...[
                        const SizedBox(width: 6),
                        Text('最佳 ${_fmt(best)}', style: const TextStyle(fontSize: 10, color: AppColors.primary)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(stage.hint, style: const TextStyle(fontSize: 10.5, color: AppColors.textHint)),
                ],
              ),
            ),
            Text(unlocked ? '${stage.questions} 题' : '未解锁', style: const TextStyle(fontSize: 10.5, color: AppColors.textHint)),
          ],
        ),
      ),
    );
  }

  // —— 游戏中 ——
  Widget _quiz(GuessProgress p) {
    final song = _current;
    final right = _picked == song.title;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        Row(
          children: [
            Text('${_era!.short} · ${_stage!.label}  ${_index + 1}/${_queue.length}',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.textHint)),
            const Spacer(),
            Icon(Icons.timer_outlined, size: 15, color: AppColors.textHint),
            const SizedBox(width: 3),
            Text(_fmt(_elapsed), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
            const SizedBox(width: 8),
            Text('答对 $_correct', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (_index + 1) / _queue.length,
            minHeight: 5,
            backgroundColor: AppColors.primaryLight,
            valueColor: const AlwaysStoppedAnimation(AppColors.primary),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(color: const Color(0xFF1C1418), borderRadius: BorderRadius.circular(18)),
          padding: const EdgeInsets.all(10),
          child: Column(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (_web != null) WebViewWidget(controller: _web!),
                      Container(color: const Color(0xFF2A1E24)),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(_playing ? Icons.volume_up_rounded : Icons.graphic_eq_rounded,
                              color: AppColors.primarySoft, size: 40),
                          const SizedBox(height: 8),
                          Text(
                            _answered
                                ? '已揭晓：${song.title}'
                                : _playing
                                    ? '正在播放 · 剩 $_left 秒'
                                    : '点下面按钮，听 20 秒前奏',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 12.5, color: Color(0xFFC9B4BC)),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onTap: _playing ? _stopClip : _playClip,
                child: Container(
                  height: 38,
                  decoration: BoxDecoration(
                    color: _playing ? const Color(0xFF4A2E38) : AppColors.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(_playing ? Icons.stop_rounded : Icons.play_arrow_rounded, size: 19, color: Colors.white),
                      const SizedBox(width: 4),
                      Text(_playing ? '停止（剩 $_left 秒）' : '听前奏 20 秒',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white)),
                    ],
                  ),
                ),
              ),
              if (_answered && _picked != null && !right) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('正确答案：${song.title} · ${_era!.short}',
                      style: const TextStyle(fontSize: 12, color: AppColors.primarySoft)),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        const Text('这是哪一首？', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        ..._options.map(_optionTile),
        if (_answered) ...[
          const SizedBox(height: 14),
          if (!right)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text('答错了 · ${song.title} 出自 ${_era!.title}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textHint)),
            ),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: ElevatedButton(
              onPressed: _next,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              ),
              child: Text(_index + 1 >= _queue.length ? '看成绩' : '下一题',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _optionTile(String option) {
    final answered = _answered;
    final isCorrect = option == _current.title;
    final isPicked = option == _picked;
    Color border = AppColors.divider;
    Color bg = AppColors.card(context);
    Color fg = Theme.of(context).colorScheme.onSurface;
    IconData? mark;
    if (answered && isCorrect) {
      border = AppColors.primary;
      bg = AppColors.primaryLight;
      fg = AppColors.primary;
      mark = Icons.check_circle_rounded;
    } else if (answered && isPicked && !isCorrect) {
      border = AppColors.textHint;
      bg = Theme.of(context).brightness == Brightness.dark ? AppColors.darkCard : const Color(0xFFF1ECEE);
      fg = AppColors.textHint;
      mark = Icons.close_rounded;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: GestureDetector(
        onTap: answered ? null : () => _pick(option),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14), border: Border.all(color: border)),
          child: Row(
            children: [
              Expanded(child: Text(option, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: fg))),
              if (mark != null) Icon(mark, size: 18, color: fg),
            ],
          ),
        ),
      ),
    );
  }

  // —— 结算 ——
  Widget _result(GuessProgress p) {
    final levelUp = p.level > _levelBefore;
    final next = _nextStageFor(_stage!);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(_passed ? Icons.emoji_events_rounded : Icons.album_rounded,
                size: 56, color: _passed ? AppColors.primary : AppColors.textHint),
            const SizedBox(height: 10),
            Text(_passed ? '过关' : '差一点',
                style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: _passed ? AppColors.primary : AppColors.textHint)),
            const SizedBox(height: 6),
            Text('答对 $_correct / ${_queue.length} · 用时 ${_fmt(_elapsed)}',
                style: const TextStyle(fontSize: 13, color: AppColors.textHint)),
            if (levelUp) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(color: AppColors.primaryLight, borderRadius: BorderRadius.circular(20)),
                child: Text('升级 Lv.${p.level} · ${p.levelTitle}',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppColors.primary)),
              ),
            ],
            const SizedBox(height: 20),
            if (_passed && next != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: SizedBox(
                  width: double.infinity, height: 46,
                  child: ElevatedButton(
                    onPressed: () => _startStage(_era!, next),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary, foregroundColor: Colors.white, elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    ),
                    child: Text('下一关 · ${next.label}', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            SizedBox(
              width: double.infinity, height: 46,
              child: OutlinedButton(
                onPressed: () => _startStage(_era!, _stage!),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                ),
                child: const Text('再玩一次（重新洗牌）', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => _showLevelCard(p),
              child: const Text('晒等级卡 · 每天 +3 抽', style: TextStyle(fontSize: 12.5, color: AppColors.primary)),
            ),
          ],
        ),
      ),
    );
  }

  GuessStage? _nextStageFor(GuessStage s) {
    if (s == GuessStage.warmup) return GuessStage.advanced;
    if (s == GuessStage.advanced) return GuessStage.master;
    return null;
  }

  // —— 等级卡 ——
  Future<void> _showLevelCard(GuessProgress p) async {
    await showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('我的 Swiftie 等级卡'),
        contentPadding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        content: SingleChildScrollView(
          child: RepaintBoundary(key: _cardKey, child: _levelCardWidget(p)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('取消')),
          FilledButton.icon(
            onPressed: () => _saveLevelCard(p),
            icon: const Icon(Icons.save_alt, size: 18),
            label: Text(p.canShareBonus ? '保存并领 +3 抽' : '保存到相册'),
          ),
        ],
      ),
    );
  }

  Widget _levelCardWidget(GuessProgress p) {
    return Container(
      width: 316,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight,
          colors: [Color(0xFFE5636E), Color(0xFFF4A6C6), Color(0xFFC08BD8)],
        ),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.graphic_eq_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 7),
              const Text('Hi, Swifties', style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w800)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(20)),
                child: const Text('猜歌等级', style: TextStyle(color: Colors.white, fontSize: 9)),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Lv.${p.level}', style: const TextStyle(color: Colors.white, fontSize: 54, height: .9, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(p.displayTitle, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          _cardStat('累计猜对', '${p.totalCorrect} 首'),
          _cardStat('Era 全通', '${p.completedEraCount} / ${kGuessEras.length}'),
          _cardStat('最拿手', p.bestEraTitle),
          const SizedBox(height: 16),
          Container(height: 1, color: Colors.white24),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text('20 年，12 个 Era。\n前奏一响，我就知道是哪一首。',
                    style: TextStyle(color: Colors.white.withValues(alpha: .92), fontSize: 11.5, height: 1.5)),
              ),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                child: QrImageView(data: 'https://hiswifties.cn', size: 52, padding: EdgeInsets.zero),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cardStat(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          SizedBox(width: 76, child: Text(label, style: TextStyle(color: Colors.white.withValues(alpha: .72), fontSize: 11))),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Future<void> _saveLevelCard(GuessProgress p) async {
    final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    final image = await boundary.toImage(pixelRatio: 3);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return;
    final b64 = base64Encode(bytes.buffer.asUint8List());
    final path = await NativeBridge.saveToGallery(base64: b64);
    var bonus = false;
    if (p.canShareBonus) bonus = await p.claimShareBonus();
    if (!mounted) return;
    Navigator.of(context).pop();
    setState(() {});
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(
        path == null
            ? '保存失败'
            : bonus
                ? '等级卡已存相册，抽卡次数 +3'
                : '等级卡已保存到系统相册',
      )),
    );
  }

  void _openCards(GuessProgress p) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GuessCardsPage(progress: p)),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  static String _fmt(int sec) {
    final m = sec ~/ 60;
    final s = sec % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}
