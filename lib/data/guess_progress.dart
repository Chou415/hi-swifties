import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'guess_bank.dart';

/// 猜歌本地档案：等级、闯关进度、最佳用时、抽卡次数与 Era 卡。
class GuessProgress {
  static const _kTotal = 'guess_total_correct';
  static const _kCleared = 'guess_cleared_stages';
  static const _kTimes = 'guess_best_times';
  static const _kEraCorrect = 'guess_era_correct';
  static const _kDrawDate = 'guess_draw_date';
  static const _kDrawsLeft = 'guess_draws_left';
  static const _kShareDate = 'guess_share_date';
  static const _kCards = 'guess_cards';
  static const _kFragments = 'guess_fragments';
  static const _kPity = 'guess_pity';
  static const _kTitle = 'guess_equipped_title';

  static const dailyDraws = 6;
  static const shareBonus = 3;

  static const levelStarts = [0, 10, 25, 45, 70, 100, 140, 190, 250, 320, 400, 500];
  static const levelTitles = [
    '新芽 Swiftie', '前奏听众', '跟唱的人', '旋律收藏家',
    'Era 旅人', '歌词考据党', '声纹侦探', '白金耳朵',
    '现场记忆体', '资深 Swiftie', '20 年同频', '时代本身',
  ];

  int totalCorrect = 0;
  Set<String> cleared = {};
  Map<String, int> bestTimes = {};
  Map<String, int> eraCorrect = {};
  String drawDate = '';
  int drawsLeft = dailyDraws;
  String shareDate = '';
  Set<String> cards = {};
  int fragments = 0;
  int pity = 0;
  String equippedTitle = '';

  static String keyOf(String era, GuessStage stage) => '$era:${stage.name}';

  int get level {
    var lv = 1;
    for (var i = 1; i < levelStarts.length; i++) {
      if (totalCorrect >= levelStarts[i]) lv = i + 1;
    }
    return lv;
  }

  String get levelTitle => levelTitles[level - 1];

  /// 已解锁的称号（当前等级及以下都能挂）。
  List<String> get unlockedTitles => levelTitles.take(level).toList();

  /// 我的页展示用：挂上的称号优先，否则用当前等级称号。
  String get displayTitle {
    final t = equippedTitle.trim();
    return t.isNotEmpty && unlockedTitles.contains(t) ? t : levelTitle;
  }

  Future<bool> equipTitle(String title) async {
    if (!unlockedTitles.contains(title)) return false;
    equippedTitle = title;
    await save();
    return true;
  }

  int get levelStart => levelStarts[level - 1];
  int get nextLevelAt => level >= levelStarts.length
      ? levelStarts.last
      : levelStarts[level];
  double get levelProgress {
    if (level >= levelStarts.length) return 1;
    final span = nextLevelAt - levelStart;
    return span <= 0 ? 1 : ((totalCorrect - levelStart) / span).clamp(0, 1);
  }

  int get completedEraCount => kGuessEras
      .where((e) => GuessStage.values.every((s) => cleared.contains(keyOf(e.id, s))))
      .length;

  String get bestEraTitle {
    if (eraCorrect.isEmpty) return '还没定';
    final id = eraCorrect.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    return kGuessEras.firstWhere((e) => e.id == id, orElse: () => kGuessEras.first).short;
  }

  int? bestTimeOf(String era, GuessStage stage) => bestTimes[keyOf(era, stage)];
  bool isCleared(String era, GuessStage stage) => cleared.contains(keyOf(era, stage));

  bool isEraUnlocked(GuessEra era) {
    final i = kGuessEras.indexOf(era);
    if (i <= 0) return true;
    final prev = kGuessEras[i - 1];
    return cleared.contains(keyOf(prev.id, GuessStage.master));
  }

  bool isStageUnlocked(GuessEra era, GuessStage stage) {
    if (!isEraUnlocked(era)) return false;
    if (stage == GuessStage.warmup) return true;
    if (stage == GuessStage.advanced) return isCleared(era.id, GuessStage.warmup);
    return isCleared(era.id, GuessStage.advanced);
  }

  static Future<GuessProgress> load() async {
    final p = await SharedPreferences.getInstance();
    final g = GuessProgress()
      ..totalCorrect = p.getInt(_kTotal) ?? 0
      ..drawsLeft = p.getInt(_kDrawsLeft) ?? dailyDraws
      ..drawDate = p.getString(_kDrawDate) ?? ''
      ..shareDate = p.getString(_kShareDate) ?? ''
      ..fragments = p.getInt(_kFragments) ?? 0
      ..pity = p.getInt(_kPity) ?? 0
      ..equippedTitle = p.getString(_kTitle) ?? '';
    final cleared = p.getStringList(_kCleared) ?? const [];
    g.cleared = cleared.toSet();
    final cards = p.getStringList(_kCards) ?? const [];
    g.cards = cards.toSet();
    final times = p.getString(_kTimes) ?? '';
    for (final row in times.split('|')) {
      final parts = row.split('=');
      if (parts.length == 2) {
        final v = int.tryParse(parts[1]);
        if (v != null) g.bestTimes[parts[0]] = v;
      }
    }
    final era = p.getString(_kEraCorrect) ?? '';
    for (final row in era.split('|')) {
      final parts = row.split('=');
      if (parts.length == 2) {
        final v = int.tryParse(parts[1]);
        if (v != null) g.eraCorrect[parts[0]] = v;
      }
    }
    g._resetDailyIfNeeded(DateTime.now());
    return g;
  }

  void _resetDailyIfNeeded(DateTime now) {
    final today = _dateKey(now);
    if (drawDate != today) {
      drawDate = today;
      drawsLeft = dailyDraws;
    }
  }

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kTotal, totalCorrect);
    await p.setStringList(_kCleared, cleared.toList());
    await p.setStringList(_kCards, cards.toList());
    await p.setString(_kTimes, bestTimes.entries.map((e) => '${e.key}=${e.value}').join('|'));
    await p.setString(_kEraCorrect, eraCorrect.entries.map((e) => '${e.key}=${e.value}').join('|'));
    await p.setString(_kDrawDate, drawDate);
    await p.setInt(_kDrawsLeft, drawsLeft);
    await p.setString(_kShareDate, shareDate);
    await p.setInt(_kFragments, fragments);
    await p.setInt(_kPity, pity);
    await p.setString(_kTitle, equippedTitle);
  }

  Future<void> recordResult({
    required GuessEra era,
    required GuessStage stage,
    required int correct,
    required int total,
    required int timeSec,
  }) async {
    totalCorrect += correct;
    eraCorrect[era.id] = (eraCorrect[era.id] ?? 0) + correct;
    if (correct >= stage.passLine) {
      cleared.add(keyOf(era.id, stage));
      final key = keyOf(era.id, stage);
      final old = bestTimes[key];
      if (old == null || timeSec < old) bestTimes[key] = timeSec;
    }
    await save();
  }

  bool get canShareBonus => shareDate != _dateKey(DateTime.now());

  /// 分享等级卡后每天一次 +3 抽。
  Future<bool> claimShareBonus() async {
    final today = _dateKey(DateTime.now());
    if (shareDate == today) return false;
    shareDate = today;
    drawsLeft += shareBonus;
    await save();
    return true;
  }

  Future<GuessCardDraw> drawCard() async {
    _resetDailyIfNeeded(DateTime.now());
    if (drawsLeft <= 0) {
      return const GuessCardDraw(eraId: '', isNew: false, fragments: 0, noChance: true);
    }
    drawsLeft -= 1;
    final all = kGuessEras.map((e) => e.id).toList();
    final missing = all.where((id) => !cards.contains(id)).toList();
    final rnd = Random();
    String id;
    var isNew = false;
    if (missing.isNotEmpty && (pity >= 9 || rnd.nextDouble() < 0.72)) {
      id = missing[rnd.nextInt(missing.length)];
      isNew = true;
    } else {
      id = all[rnd.nextInt(all.length)];
    }
    var gotFragments = 0;
    if (isNew) {
      cards.add(id);
      pity = 0;
    } else {
      gotFragments = 5;
      fragments += gotFragments;
      pity += 1;
    }
    await save();
    return GuessCardDraw(eraId: id, isNew: isNew, fragments: gotFragments);
  }

  Future<bool> craftMissing(String eraId) async {
    if (cards.contains(eraId) || fragments < 10) return false;
    fragments -= 10;
    cards.add(eraId);
    pity = 0;
    await save();
    return true;
  }

  GuessEra? eraById(String id) {
    for (final e in kGuessEras) {
      if (e.id == id) return e;
    }
    return null;
  }
}

class GuessCardDraw {
  final String eraId;
  final bool isNew;
  final int fragments;
  final bool noChance;

  const GuessCardDraw({
    required this.eraId,
    required this.isNew,
    required this.fragments,
    this.noChance = false,
  });
}
