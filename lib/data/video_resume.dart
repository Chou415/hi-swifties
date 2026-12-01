import 'package:shared_preferences/shared_preferences.dart';

/// 每条视频看到哪，本地记一笔；下次进来接着播。
///
/// 只存秒数，不进云端；视频看完（接近结尾）自动清掉，不留下次从头的旧位置。
class VideoResume {
  static const String _prefix = 'video_resume_';

  static String _key(String videoId) => '$_prefix$videoId';

  static Future<Duration?> load(String videoId) async {
    if (videoId.isEmpty) return null;
    final sp = await SharedPreferences.getInstance();
    final sec = sp.getDouble(_key(videoId));
    if (sec == null || sec <= 0) return null;
    return Duration(milliseconds: (sec * 1000).round());
  }

  static Future<void> save(String videoId, Duration position) async {
    if (videoId.isEmpty) return;
    final sp = await SharedPreferences.getInstance();
    await sp.setDouble(_key(videoId), position.inMilliseconds / 1000);
  }

  static Future<void> clear(String videoId) async {
    if (videoId.isEmpty) return;
    final sp = await SharedPreferences.getInstance();
    await sp.remove(_key(videoId));
  }
}
