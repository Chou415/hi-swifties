import 'dart:async';

import 'auth_store.dart';
import 'favorite_store.dart';
import 'user_store.dart';

/// 账号云同步：把积分、签到、收藏同步到后端，换机/重装/清缓存后能还原。
///
/// 合并口径：积分、流量取较大值；签到日期、收藏取并集；积分明细按
/// 「时间+原因+分值」去重。首次登录旧用户时，本机数据会被推上云端，
/// 不会因为先拉云端空数据而把老数据清掉。
class UserSync {
  static AuthStore? _auth;
  static UserStore? _user;
  static FavoriteStore? _fav;
  static Timer? _timer;
  static bool _busy = false;
  static String? _lastToken;
  static bool _bound = false;

  static void bind({
    required AuthStore auth,
    required UserStore user,
    required FavoriteStore favorites,
  }) {
    _auth = auth;
    _user = user;
    _fav = favorites;
    if (_bound) return;
    _bound = true;
    user.onChanged = _schedule;
    favorites.onChanged = _schedule;
    _lastToken = auth.token;
    auth.addListener(_onAuth);
  }

  static void _onAuth() {
    final token = _auth?.token;
    if (token == _lastToken) return;
    _lastToken = token;
    if (token != null && token.isNotEmpty) {
      // 登录（含切换账号）后立刻拉一次云端并合并
      unawaited(pullMerge());
    }
  }

  static void _schedule() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 900), () => unawaited(_push()));
  }

  static bool get _canSync {
    final token = _auth?.token;
    return token != null && token.isNotEmpty && _auth?.remoteService != null;
  }

  /// 启动/登录时调用：拉云端 → 与本机合并 → 回传合并结果
  static Future<void> pullMerge() async {
    if (!_canSync) return;
    final auth = _auth!;
    final user = _user!;
    final fav = _fav!;
    try {
      final remote = await auth.remoteService!.fetchUserData();
      if (remote == null || remote.isEmpty) {
        // 云端还是空的：把本机老数据推上去（老用户升级不被清空）
        await _pushNow();
        return;
      }
      await user.applyCloud(remote);
      final remoteFavs = (remote['favoriteAlbums'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const <String>[];
      await fav.applyCloud(remoteFavs);
      await _pushNow();
    } catch (_) {
      // 网络问题不影响本地使用，下次启动再同步
    }
  }

  static Future<void> _push() async {
    if (_busy) return;
    await _pushNow();
  }

  static Future<void> _pushNow() async {
    if (!_canSync || _busy) return;
    _busy = true;
    try {
      final payload = <String, dynamic>{
        ..._user!.cloudSnapshot(),
        'favoriteAlbums': _fav!.ids,
      };
      await _auth!.remoteService!.pushUserData(payload);
    } catch (_) {
      // 静默失败
    } finally {
      _busy = false;
    }
  }
}
