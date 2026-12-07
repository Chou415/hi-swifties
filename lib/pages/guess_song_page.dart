import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../theme/app_colors.dart';

/// 听前奏猜歌：音源走 B 站播放器，画面隐藏只留声音（每题 20 秒）
class GuessSongPage extends StatefulWidget {
  const GuessSongPage({super.key});

  @override
  State<GuessSongPage> createState() => _GuessSongPageState();
}

class _GuessSong {
  final String title;
  final String album;
  final String bvid;
  final int startSec;

  const _GuessSong(this.title, this.album, this.bvid, this.startSec);
}

const List<_GuessSong> _songBank = [
  _GuessSong('Love Story', 'Fearless', 'BV1WcWq66E5H', 20),
  _GuessSong('You Belong With Me', 'Fearless', 'BV1hx411E73Q', 18),
  _GuessSong('Blank Space', '1989', 'BV15uvKeREk4', 18),
  _GuessSong('Style', '1989', 'BV1jv4WeHE4Z', 18),
  _GuessSong('Shake It Off', '1989', 'BV1Ub3je7E3F', 16),
  _GuessSong('Wildest Dreams', '1989', 'BV1RVepewEuq', 18),
  _GuessSong('Look What You Made Me Do', 'reputation', 'BV1LWuTzpEsD', 16),
  _GuessSong('cardigan', 'folklore', 'BV1Pf4y1d7Az', 18),
  _GuessSong('Cruel Summer', 'Lover', 'BV1xPp4evEsh', 16),
  _GuessSong('Anti-Hero', 'Midnights', 'BV1FPS2YhEf7', 18),
];

class _GuessSongPageState extends State<GuessSongPage> {
  static const int _rounds = 10;
  static const int _clipSeconds = 20;
  static const String _bestKey = 'guess_song_best';

  late List<_GuessSong> _queue;
  late List<String> _options;
  int _index = 0;
  int _score = 0;
  int _combo = 0;
  int _best = 0;
  bool _answered = false;
  String? _picked;
  bool _playing = false;
  bool _finished = false;

  WebViewController? _web;
  Timer? _clipTimer;
  Timer? _tickTimer;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    _startRound();
    _loadBest();
  }

  @override
  void dispose() {
    _clipTimer?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadBest() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _best = prefs.getInt(_bestKey) ?? 0);
  }

  void _startRound() {
    _queue = List<_GuessSong>.from(_songBank)..shuffle(Random());
    _index = 0;
    _score = 0;
    _combo = 0;
    _finished = false;
    _prepareQuestion();
  }

  void _prepareQuestion() {
    _clipTimer?.cancel();
    _tickTimer?.cancel();
    _web = null;
    _playing = false;
    _left = 0;
    _answered = false;
    _picked = null;
    final correct = _queue[_index].title;
    final pool = _songBank
        .map((s) => s.title)
        .where((t) => t != correct)
        .toList()
      ..shuffle(Random());
    _options = [correct, ...pool.take(3)]..shuffle(Random());
  }

  _GuessSong get _current => _queue[_index];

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

    // 安卓 WebView 默认要求用户手势才能出声，关掉它，内嵌播放器才能自动播放
    if (defaultTargetPlatform == TargetPlatform.android) {
      (controller.platform as AndroidWebViewController)
          .setMediaPlaybackRequiresUserGesture(false);
    }

    setState(() {
      _web = controller;
      _playing = true;
      _left = _clipSeconds;
    });
    _clipTimer?.cancel();
    _clipTimer = Timer(const Duration(seconds: _clipSeconds), _stopClip);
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

  /// 页面加载后兜底解除静音并触发播放：部分机型自动播放仍被拦，
  /// 等播放器把 video 元素挂上来后再主动 play 几次。
  Future<void> _unlockAudio(WebViewController controller) async {
    const js = '''
    (function () {
      function go() {
        var v = document.querySelector('video');
        if (v) { v.muted = false; if (v.play) { v.play(); } }
      }
      go();
      setTimeout(go, 600);
      setTimeout(go, 1500);
    })();
    ''';
    try {
      await controller.runJavaScript(js);
    } catch (_) {}
  }

  Future<void> _pick(String option) async {
    if (_answered) return;
    _stopClip();
    final right = option == _current.title;
    setState(() {
      _answered = true;
      _picked = option;
      if (right) {
        _combo += 1;
        _score += 10 + (_combo > 1 ? 5 : 0);
      } else {
        _combo = 0;
      }
    });
  }

  Future<void> _next() async {
    if (_index + 1 >= _rounds) {
      _stopClip();
      final prefs = await SharedPreferences.getInstance();
      if (_score > _best) {
        _best = _score;
        await prefs.setInt(_bestKey, _score);
      }
      if (!mounted) return;
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _index += 1;
      _prepareQuestion();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('听前奏猜歌'),
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        foregroundColor: Theme.of(context).colorScheme.onSurface,
      ),
      body: SafeArea(
        child: _finished ? _resultView() : _quizView(),
      ),
    );
  }

  // —— 游戏中 ——
  Widget _quizView() {
    final song = _current;
    final right = _picked == song.title;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        Row(
          children: [
            Text(
              '第 ${_index + 1} / $_rounds 题',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              '$_score 分',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            if (_combo > 1) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '连对 $_combo',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: (_index + 1) / _rounds,
            minHeight: 5,
            backgroundColor: AppColors.primaryLight,
            valueColor: const AlwaysStoppedAnimation(AppColors.primary),
          ),
        ),
        const SizedBox(height: 18),
        // 播放区
        Container(
          decoration: BoxDecoration(
            color: const Color(0xFF1C1418),
            borderRadius: BorderRadius.circular(18),
          ),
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
                      // 底层 WebView 只负责出声；画面被上面的遮罩盖住，不看 MV 线索
                      if (_web != null) WebViewWidget(controller: _web!),
                      Container(color: const Color(0xFF2A1E24)),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _playing
                                ? Icons.volume_up_rounded
                                : Icons.graphic_eq_rounded,
                            color: AppColors.primarySoft,
                            size: 42,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _answered
                                ? '已揭晓：${song.title}'
                                : _playing
                                    ? '正在播放 · 剩 $_left 秒'
                                    : '点下面按钮，听 $_clipSeconds 秒前奏',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: Color(0xFFC9B4BC),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: _playing ? _stopClip : _playClip,
                      child: Container(
                        height: 38,
                        decoration: BoxDecoration(
                          color: _playing
                              ? const Color(0xFF4A2E38)
                              : AppColors.primary,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              _playing
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                              size: 19,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _playing ? '停止（剩 $_left 秒）' : '听前奏 $_clipSeconds 秒',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (_answered && _picked != null && !right) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '正确答案：${song.title} · ${song.album}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.primarySoft,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          '这是哪一首？',
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        ..._options.map(_optionTile),
        if (_answered) ...[
          const SizedBox(height: 14),
          if (!right)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                '答错了 · ${song.title} 出自 ${song.album}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textHint,
                ),
              ),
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              child: Text(
                _index + 1 >= _rounds ? '看成绩' : '下一题',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              ),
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
      bg = Theme.of(context).brightness == Brightness.dark
          ? AppColors.darkCard
          : const Color(0xFFF1ECEE);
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
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  option,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: fg,
                  ),
                ),
              ),
              if (mark != null) Icon(mark, size: 18, color: fg),
            ],
          ),
        ),
      ),
    );
  }

  // —— 结算 ——
  Widget _resultView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.album_rounded, size: 56, color: AppColors.primary),
            const SizedBox(height: 14),
            Text(
              '$_score 分',
              style: TextStyle(
                fontSize: 40,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _score >= 100
                  ? '全对级别，你比 Taylor 还熟 Taylor'
                  : _score >= 60
                      ? '资深 Swiftie，前奏一起就有画面了'
                      : '继续听，每个 Era 都值得多听几遍',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppColors.textHint),
            ),
            const SizedBox(height: 10),
            Text(
              '历史最高 $_best 分',
              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: () => setState(_startRound),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
                child: const Text(
                  '再来一局',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(
                '先不玩了',
                style: TextStyle(fontSize: 13, color: AppColors.textHint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
