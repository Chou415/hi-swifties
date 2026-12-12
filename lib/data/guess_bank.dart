import 'package:flutter/material.dart';

/// 猜歌关卡：每个 Era 三档，难度按博物馆热度榜的分层来。
enum GuessStage { warmup, advanced, master }

extension GuessStageX on GuessStage {
  String get label => switch (this) {
        GuessStage.warmup => '热身',
        GuessStage.advanced => '进阶',
        GuessStage.master => '骨灰',
      };

  String get hint => switch (this) {
        GuessStage.warmup => '热度榜 Top 10 · 前奏一响就能跟唱',
        GuessStage.advanced => '热度榜 11–30 · 要听过几遍才稳',
        GuessStage.master => '榜外深度曲 · 真粉丝才抓得住',
      };

  int get questions => 3;
  int get passLine => 2;
}

class GuessSong {
  final String title;
  final String bvid;
  final int startSec;
  final int rank;
  final GuessStage stage;

  const GuessSong({
    required this.title,
    required this.bvid,
    required this.startSec,
    required this.rank,
    required this.stage,
  });
}

class GuessEra {
  final String id;
  final String title;
  final String short;
  final int year;
  final Color color;
  final Color color2;
  final List<GuessSong> songs;

  const GuessEra({
    required this.id,
    required this.title,
    required this.short,
    required this.year,
    required this.color,
    required this.color2,
    required this.songs,
  });

  List<GuessSong> songsOf(GuessStage stage) =>
      songs.where((s) => s.stage == stage).toList();

  /// 每个 Era 专属的封面、符号和一句气质标签。
  String get coverAsset => switch (id) {
        'debut' => 'assets/covers/taylor_swift.jpg',
        'fearless' => 'assets/covers/fearless.jpg',
        'speak_now' => 'assets/covers/speak_now.jpg',
        'red' => 'assets/covers/red.jpg',
        '1989' => 'assets/covers/1989.jpg',
        'reputation' => 'assets/covers/reputation.jpg',
        'lover' => 'assets/covers/lover.jpg',
        'folklore' => 'assets/covers/folklore.jpg',
        'evermore' => 'assets/covers/evermore.jpg',
        'midnights' => 'assets/covers/midnights.jpg',
        'ttpd' => 'assets/covers/ttpd.jpg',
        'showgirl' => 'assets/covers/showgirl.jpg',
        _ => 'assets/covers/taylor_swift.jpg',
      };

  IconData get motif => switch (id) {
        'debut' => Icons.music_note_rounded,
        'fearless' => Icons.auto_awesome_rounded,
        'speak_now' => Icons.local_florist_rounded,
        'red' => Icons.favorite_rounded,
        '1989' => Icons.camera_alt_rounded,
        'reputation' => Icons.bolt_rounded,
        'lover' => Icons.home_rounded,
        'folklore' => Icons.park_rounded,
        'evermore' => Icons.nightlight_round,
        'midnights' => Icons.bedtime_rounded,
        'ttpd' => Icons.edit_note_rounded,
        'showgirl' => Icons.theater_comedy_rounded,
        _ => Icons.music_note_rounded,
      };

  /// 每个 Era 的三个代表元素（来自粉丝圈共识的视觉符号）。
  List<String> get elements => switch (id) {
        'debut' => const ['吉他', '牛仔靴', '13'],
        'fearless' => const ['金色', '星光', '13'],
        'speak_now' => const ['紫裙', '城堡', '亲笔'],
        'red' => const ['围巾', '秋叶', '红唇'],
        '1989' => const ['拍立得', '海鸥', '纸飞机'],
        'reputation' => const ['蛇', '报纸', '黑'],
        'lover' => const ['爱心', '彩虹', '小屋'],
        'folklore' => const ['开衫', '镜球', '森林'],
        'evermore' => const ['格纹', '枯树', '羽毛笔'],
        'midnights' => const ['时钟', '月亮', '星星'],
        'ttpd' => const ['打字机', '诗稿', '幽灵'],
        'showgirl' => const ['舞台', '羽毛', '橙'],
        _ => const [],
      };

  String get motto => switch (id) {
        'debut' => '薄荷绿 · 一把吉他',
        'fearless' => '金色 · 无畏',
        'speak_now' => '紫色 · 亲笔',
        'red' => '红色 · 22',
        '1989' => '蓝 · 纽约',
        'reputation' => '黑 · 蛇',
        'lover' => '粉 · 小屋',
        'folklore' => '灰 · 林间',
        'evermore' => '棕 · 常青',
        'midnights' => '深蓝 · 午夜',
        'ttpd' => '米白 · 诗',
        'showgirl' => '橙 · 舞台',
        _ => '',
      };
}

/// 12 个 Era × 6 首 = 72 首。
/// rank 来自博物馆热度榜 + 同 Era 内热度顺位；难度按 rank 分三层，
/// 保证每个 Era 都是 2 热身、2 进阶、2 骨灰。
const List<GuessEra> kGuessEras = [
  GuessEra(
    id: 'debut', title: 'Taylor Swift', short: 'Debut', year: 2006,
    color: Color(0xFF7FB7A8), color2: Color(0xFF3F786C),
    songs: [
      GuessSong(title: 'Our Song', bvid: 'BV189xr6BEZQ', startSec: 18, rank: 7, stage: GuessStage.warmup),
      GuessSong(title: 'Teardrops on My Guitar', bvid: 'BV1yp4y1n7Rm', startSec: 18, rank: 8, stage: GuessStage.warmup),
      GuessSong(title: 'Picture to Burn', bvid: 'BV1fz411e7rP', startSec: 17, rank: 22, stage: GuessStage.advanced),
      GuessSong(title: 'Tim McGraw', bvid: 'BV1rz411i72X', startSec: 18, rank: 28, stage: GuessStage.advanced),
      GuessSong(title: "Should've Said No", bvid: 'BV1JG4y177VY', startSec: 18, rank: 40, stage: GuessStage.master),
      GuessSong(title: "Mary's Song (Oh My My My)", bvid: 'BV1m4411r7rE', startSec: 18, rank: 55, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'fearless', title: 'Fearless', short: 'Fearless', year: 2008,
    color: Color(0xFFD9B25F), color2: Color(0xFF9A6B1F),
    songs: [
      GuessSong(title: 'Love Story', bvid: 'BV1WcWq66E5H', startSec: 20, rank: 5, stage: GuessStage.warmup),
      GuessSong(title: 'You Belong With Me', bvid: 'BV1hx411E73Q', startSec: 18, rank: 7, stage: GuessStage.warmup),
      GuessSong(title: 'White Horse', bvid: 'BV1pv411y7s8', startSec: 18, rank: 18, stage: GuessStage.advanced),
      GuessSong(title: 'Fifteen', bvid: 'BV1Zy4y1r7ax', startSec: 18, rank: 24, stage: GuessStage.advanced),
      GuessSong(title: 'Forever & Always', bvid: 'BV19r421t7kx', startSec: 18, rank: 38, stage: GuessStage.master),
      GuessSong(title: 'The Best Day', bvid: 'BV1qf4y1p7SY', startSec: 18, rank: 50, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'speak_now', title: 'Speak Now', short: 'Speak Now', year: 2010,
    color: Color(0xFF9B7BC4), color2: Color(0xFF5E3F86),
    songs: [
      GuessSong(title: 'Mine', bvid: 'BV1BM411o77u', startSec: 18, rank: 9, stage: GuessStage.warmup),
      GuessSong(title: 'Back to December', bvid: 'BV1gd4y147Ju', startSec: 18, rank: 10, stage: GuessStage.warmup),
      GuessSong(title: 'Mean', bvid: 'BV1SA411P7vL', startSec: 18, rank: 17, stage: GuessStage.advanced),
      GuessSong(title: 'Enchanted', bvid: 'BV1eN411m7dQ', startSec: 18, rank: 20, stage: GuessStage.advanced),
      GuessSong(title: 'Dear John', bvid: 'BV12p4y1V7e3', startSec: 18, rank: 35, stage: GuessStage.master),
      GuessSong(title: 'Last Kiss', bvid: 'BV14P4y1b7yh', startSec: 18, rank: 45, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'red', title: 'Red', short: 'Red', year: 2012,
    color: Color(0xFFA83E35), color2: Color(0xFF6E1F1A),
    songs: [
      GuessSong(title: 'I Knew You Were Trouble', bvid: 'BV1z8XpYKEwJ', startSec: 18, rank: 6, stage: GuessStage.warmup),
      GuessSong(title: '22', bvid: 'BV1ABJK6gEHY', startSec: 18, rank: 8, stage: GuessStage.warmup),
      GuessSong(title: 'All Too Well', bvid: 'BV1KF411h7Gy', startSec: 18, rank: 11, stage: GuessStage.advanced),
      GuessSong(title: 'We Are Never Ever Getting Back Together', bvid: 'BV1hZ4y1N7GK', startSec: 18, rank: 14, stage: GuessStage.advanced),
      GuessSong(title: 'State of Grace', bvid: 'BV1Dd4y1i7ae', startSec: 18, rank: 32, stage: GuessStage.master),
      GuessSong(title: 'Holy Ground', bvid: 'BV1AJ4m1t7Vq', startSec: 18, rank: 42, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: '1989', title: '1989', short: '1989', year: 2014,
    color: Color(0xFF8FB8CF), color2: Color(0xFF4E7D96),
    songs: [
      GuessSong(title: 'Shake It Off', bvid: 'BV1Ub3je7E3F', startSec: 16, rank: 4, stage: GuessStage.warmup),
      GuessSong(title: 'Blank Space', bvid: 'BV15uvKeREk4', startSec: 18, rank: 2, stage: GuessStage.warmup),
      GuessSong(title: 'Style', bvid: 'BV1jv4WeHE4Z', startSec: 18, rank: 6, stage: GuessStage.advanced),
      GuessSong(title: 'Wildest Dreams', bvid: 'BV1RVepewEuq', startSec: 18, rank: 13, stage: GuessStage.advanced),
      GuessSong(title: 'Clean', bvid: 'BV16u4y1775V', startSec: 18, rank: 30, stage: GuessStage.master),
      GuessSong(title: 'New Romantics', bvid: 'BV1ks411z72m', startSec: 18, rank: 40, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'reputation', title: 'reputation', short: 'reputation', year: 2017,
    color: Color(0xFF3A3A3A), color2: Color(0xFF121212),
    songs: [
      GuessSong(title: 'Look What You Made Me Do', bvid: 'BV1LWuTzpEsD', startSec: 16, rank: 5, stage: GuessStage.warmup),
      GuessSong(title: 'Delicate', bvid: 'BV1HW411s7HM', startSec: 18, rank: 9, stage: GuessStage.warmup),
      GuessSong(title: '...Ready for It?', bvid: 'BV1zFgqz5EWc', startSec: 18, rank: 16, stage: GuessStage.advanced),
      GuessSong(title: 'End Game', bvid: 'BV1pW411n7gB', startSec: 18, rank: 22, stage: GuessStage.advanced),
      GuessSong(title: 'Getaway Car', bvid: 'BV17E411L7ti', startSec: 18, rank: 28, stage: GuessStage.master),
      GuessSong(title: 'Dress', bvid: 'BV1qs411u7YE', startSec: 18, rank: 45, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'lover', title: 'Lover', short: 'Lover', year: 2019,
    color: Color(0xFFE59AA8), color2: Color(0xFFB05A6E),
    songs: [
      GuessSong(title: 'Cruel Summer', bvid: 'BV1xPp4evEsh', startSec: 16, rank: 3, stage: GuessStage.warmup),
      GuessSong(title: 'Lover', bvid: 'BV1HA411c7mW', startSec: 18, rank: 10, stage: GuessStage.warmup),
      GuessSong(title: 'You Need to Calm Down', bvid: 'BV1G4411G7Pt', startSec: 18, rank: 15, stage: GuessStage.advanced),
      GuessSong(title: 'The Man', bvid: 'BV1i7411N7xQ', startSec: 18, rank: 25, stage: GuessStage.advanced),
      GuessSong(title: 'Paper Rings', bvid: 'BV1p84y1Q7Kq', startSec: 18, rank: 35, stage: GuessStage.master),
      GuessSong(title: 'Death by a Thousand Cuts', bvid: 'BV1RaoaYhEPH', startSec: 18, rank: 40, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'folklore', title: 'folklore', short: 'folklore', year: 2020,
    color: Color(0xFF8E9A8B), color2: Color(0xFF4B5A49),
    songs: [
      GuessSong(title: 'cardigan', bvid: 'BV1Pf4y1d7Az', startSec: 18, rank: 7, stage: GuessStage.warmup),
      GuessSong(title: 'exile', bvid: 'BV1aw411Z7yT', startSec: 18, rank: 12, stage: GuessStage.warmup),
      GuessSong(title: 'the 1', bvid: 'BV1G54y1D74L', startSec: 18, rank: 18, stage: GuessStage.advanced),
      GuessSong(title: 'betty', bvid: 'BV1Fr4y1q7AY', startSec: 18, rank: 20, stage: GuessStage.advanced),
      GuessSong(title: 'peace', bvid: 'BV1sa4y1E7MK', startSec: 18, rank: 35, stage: GuessStage.master),
      GuessSong(title: 'hoax', bvid: 'BV1LZ4y1N7iY', startSec: 18, rank: 50, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'evermore', title: 'evermore', short: 'evermore', year: 2020,
    color: Color(0xFFA97A4E), color2: Color(0xFF68462A),
    songs: [
      GuessSong(title: 'willow', bvid: 'BV1nX4y1u7Jy', startSec: 18, rank: 8, stage: GuessStage.warmup),
      GuessSong(title: 'champagne problems', bvid: 'BV1az421h7UV', startSec: 18, rank: 11, stage: GuessStage.warmup),
      GuessSong(title: 'no body, no crime', bvid: 'BV1ak4y1G7pE', startSec: 18, rank: 19, stage: GuessStage.advanced),
      GuessSong(title: 'tolerate it', bvid: 'BV1v54y147M2', startSec: 18, rank: 26, stage: GuessStage.advanced),
      GuessSong(title: 'coney island', bvid: 'BV1jwBsYPExj', startSec: 18, rank: 38, stage: GuessStage.master),
      GuessSong(title: 'ivy', bvid: 'BV1J3411x7ct', startSec: 18, rank: 42, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'midnights', title: 'Midnights', short: 'Midnights', year: 2022,
    color: Color(0xFF2E3B63), color2: Color(0xFF141B33),
    songs: [
      GuessSong(title: 'Anti-Hero', bvid: 'BV1FPS2YhEf7', startSec: 18, rank: 4, stage: GuessStage.warmup),
      GuessSong(title: 'Karma', bvid: 'BV1id4y1f7Fc', startSec: 18, rank: 9, stage: GuessStage.warmup),
      GuessSong(title: 'Lavender Haze', bvid: 'BV1CT411y7W2', startSec: 18, rank: 14, stage: GuessStage.advanced),
      GuessSong(title: 'Bejeweled', bvid: 'BV1RR4y1f7f2', startSec: 18, rank: 18, stage: GuessStage.advanced),
      GuessSong(title: 'Question...?', bvid: 'BV1y44y1X7wK', startSec: 18, rank: 30, stage: GuessStage.master),
      GuessSong(title: 'Paris', bvid: 'BV1Tz421m7FT', startSec: 18, rank: 40, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'ttpd', title: 'The Tortured Poets Department', short: 'TTPD', year: 2024,
    color: Color(0xFFD8CFC2), color2: Color(0xFF8B8070),
    songs: [
      GuessSong(title: 'Fortnight', bvid: 'BV1dr42137TJ', startSec: 18, rank: 6, stage: GuessStage.warmup),
      GuessSong(title: 'I Can Do It With a Broken Heart', bvid: 'BV1bUHH6vESm', startSec: 18, rank: 10, stage: GuessStage.warmup),
      GuessSong(title: 'So Long, London', bvid: 'BV1ei42127fX', startSec: 18, rank: 16, stage: GuessStage.advanced),
      GuessSong(title: 'Down Bad', bvid: 'BV1uZ421n7BN', startSec: 18, rank: 20, stage: GuessStage.advanced),
      GuessSong(title: 'But Daddy I Love Him', bvid: 'BV1bw4m127Tk', startSec: 18, rank: 32, stage: GuessStage.master),
      GuessSong(title: 'The Tortured Poets Department', bvid: 'BV1VJ4m1W7uq', startSec: 18, rank: 36, stage: GuessStage.master),
    ],
  ),
  GuessEra(
    id: 'showgirl', title: 'The Life of a Showgirl', short: 'Showgirl', year: 2025,
    color: Color(0xFFD96C78), color2: Color(0xFF8E3345),
    songs: [
      GuessSong(title: 'The Fate of Ophelia', bvid: 'BV1os1PBDEmK', startSec: 18, rank: 1, stage: GuessStage.warmup),
      GuessSong(title: 'Opalite', bvid: 'BV1sRFkz1EXW', startSec: 18, rank: 3, stage: GuessStage.warmup),
      GuessSong(title: 'Elizabeth Taylor', bvid: 'BV1krXCBZERC', startSec: 18, rank: 12, stage: GuessStage.advanced),
      GuessSong(title: 'Actually Romantic', bvid: 'BV1gxsuz9E46', startSec: 18, rank: 17, stage: GuessStage.advanced),
      GuessSong(title: 'CANCELLED!', bvid: 'BV1aEx4zLEzv', startSec: 18, rank: 28, stage: GuessStage.master),
      GuessSong(title: 'Honey', bvid: 'BV1FAxszUEg5', startSec: 18, rank: 34, stage: GuessStage.master),
    ],
  ),
];
