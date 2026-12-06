import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'native_bridge.dart';

/// 把「听这首歌」交给正版平台：优先唤起 QQ 音乐 App，
/// 没装就落到官网搜索页；用户也可以选网易云。
///
/// 不托管任何音频，只做深链跳转，版权归平台。
class MusicLink {
  MusicLink._();

  /// 搜索关键词：歌名 + 专辑 + 歌手，命中率比只搜歌名高
  static String keywordOf(String track, String album) =>
      '$track $album Taylor Swift';

  static String _enc(String s) => Uri.encodeComponent(s);

  /// QQ 音乐 App 内的搜索深链
  static String qqApp(String keyword) =>
      'qqmusic://qq.com/ui/search?p=1&w=${_enc(keyword)}';

  /// QQ 音乐官网搜索页（App 没装时的兜底，网页上仍能一键进 App）
  static String qqWeb(String keyword) =>
      'https://y.qq.com/n/ryqq/search?w=${_enc(keyword)}';

  /// 网易云音乐搜索页（搜索类型 10 = 单曲）
  static String neteaseWeb(String keyword) =>
      'https://music.163.com/#/search/m/?s=${_enc(keyword)}&type=10';

  /// 网易云 App 深链
  static String neteaseApp(String keyword) =>
      'orpheus://search?keyword=${_enc(keyword)}';

  /// 网易云单曲：知道 song id 就能直接落到那首歌，点开即播
  static String neteaseSongApp(String id) => 'orpheus://song/$id';

  static String neteaseSongWeb(String id) =>
      'https://music.163.com/m/song?id=$id';

  /// 直接唤起 QQ 音乐；失败则打开网页版。返回是否成功交给外部应用。
  static Future<bool> openQQ(String keyword) async {
    if (await NativeBridge.openUrl(qqApp(keyword))) return true;
    return NativeBridge.openUrl(qqWeb(keyword));
  }

  /// 直接唤起网易云；失败则打开网页版。
  /// 有网易云 song id 时直接进单曲页（这是目前唯一能「点开就播」的路径）
  static Future<bool> openNeteaseSong(String id) async {
    if (await NativeBridge.openUrl(neteaseSongApp(id))) return true;
    return NativeBridge.openUrl(neteaseSongWeb(id));
  }

  static Future<bool> openNetease(String keyword) async {
    if (await NativeBridge.openUrl(neteaseApp(keyword))) return true;
    return NativeBridge.openUrl(neteaseWeb(keyword));
  }

  /// 单曲跳转：先 QQ 音乐，失败后给一个「换网易云」的入口
  static Future<void> openTrack(
    BuildContext context, {
    required String track,
    required String album,
  }) async {
    final kw = keywordOf(track, album);
    final ok = await openQQ(kw);
    if (!context.mounted) return;
    if (ok) {
      // QQ 音乐的公开深链只能到搜索结果页，进 App 后不会自己播，得点第一首
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('已在 QQ 音乐里搜这首歌，点第一条就能听'),
          duration: const Duration(seconds: 3),
          action: SnackBarAction(
            label: '网页版',
            onPressed: () => NativeBridge.openUrl(qqWeb(kw)),
          ),
        ),
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('没能唤起 QQ 音乐，试试网易云'),
        action: SnackBarAction(
          label: '网易云',
          onPressed: () => openNetease(kw),
        ),
      ),
    );
  }

  /// 让用户自己选平台：底部弹一层，两个官方入口
  static Future<void> showPlatformSheet(
    BuildContext context, {
    required String track,
    required String album,
  }) async {
    final kw = keywordOf(track, album);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '去正版平台听《$track》',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '跳转官方 App 播放，曲库与会员权益都在平台侧',
                  style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
                ),
              ),
            ),
            ListTile(
              leading: const CircleAvatar(
                radius: 16,
                backgroundColor: Color(0xFF31C27C),
                child: Icon(Icons.music_note, color: Colors.white, size: 18),
              ),
              title: const Text('QQ 音乐'),
              subtitle: const Text('曲库最全 · 会打开搜索结果页'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () {
                Navigator.of(sheetContext).pop();
                openQQ(kw);
              },
            ),
            ListTile(
              leading: const CircleAvatar(
                radius: 16,
                backgroundColor: Color(0xFFE23A3A),
                child: Icon(Icons.forum_outlined, color: Colors.white, size: 18),
              ),
              title: const Text('网易云音乐'),
              subtitle: const Text('评论氛围好 · 有单曲页可直达'),
              trailing: const Icon(Icons.open_in_new, size: 18),
              onTap: () {
                Navigator.of(sheetContext).pop();
                openNetease(kw);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
