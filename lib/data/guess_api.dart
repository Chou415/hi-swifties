import 'api_client.dart';

/// 猜歌 PK 榜：只上传「过关局」的最快用时，服务端按用时升序排。
class GuessApi {
  static Future<void> submit({
    required String era,
    required String stage,
    required int correct,
    required int total,
    required int timeSec,
    required int level,
  }) async {
    final api = ApiClient.instance;
    if (!api.online || (api.token ?? '').isEmpty) return;
    await api.post('/api/guess/score', {
      'era': era,
      'stage': stage,
      'correct': correct,
      'total': total,
      'timeSec': timeSec,
      'level': level,
    });
  }

  static Future<GuessBoard?> board({String period = 'week'}) async {
    final api = ApiClient.instance;
    if (!api.online) return null;
    try {
      final data = await api.get('/api/guess/leaderboard', query: {'period': period});
      if (data is! Map) return null;
      return GuessBoard.fromJson(Map<String, dynamic>.from(data));
    } catch (_) {
      return null;
    }
  }
}

class GuessBoardRow {
  final int rank;
  final String name;
  final String avatar;
  final int level;
  final int correct;
  final int timeSec;
  final String era;
  final bool me;

  const GuessBoardRow({
    required this.rank,
    required this.name,
    required this.avatar,
    required this.level,
    required this.correct,
    required this.timeSec,
    required this.era,
    required this.me,
  });

  factory GuessBoardRow.fromJson(Map<String, dynamic> j) => GuessBoardRow(
        rank: (j['rank'] as num?)?.toInt() ?? 0,
        name: j['name']?.toString() ?? 'Swiftie',
        avatar: j['avatar']?.toString() ?? '',
        level: (j['level'] as num?)?.toInt() ?? 1,
        correct: (j['correct'] as num?)?.toInt() ?? 0,
        timeSec: (j['timeSec'] as num?)?.toInt() ?? 0,
        era: j['era']?.toString() ?? '',
        me: j['me'] == true,
      );
}

class GuessBoard {
  final List<GuessBoardRow> rows;
  final GuessBoardRow? me;

  const GuessBoard({required this.rows, this.me});

  factory GuessBoard.fromJson(Map<String, dynamic> j) => GuessBoard(
        rows: (j['rows'] as List? ?? const [])
            .whereType<Map>()
            .map((e) => GuessBoardRow.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
        me: j['me'] is Map
            ? GuessBoardRow.fromJson(Map<String, dynamic>.from(j['me'] as Map))
            : null,
      );
}
