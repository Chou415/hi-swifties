import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth_api.dart';

/// 本地账号记录（仅在后端未配置时用作离线兜底）
class LocalAccount {
  final String email; // 邮箱账号
  final String nickname; // 昵称
  final String password; // 占位密码（本地明文，仅离线模式使用）

  const LocalAccount({
    required this.email,
    required this.nickname,
    required this.password,
  });

  factory LocalAccount.fromJson(Map<String, dynamic> json) => LocalAccount(
        email: json['email'] as String,
        nickname: json['nickname'] as String,
        password: json['password'] as String,
      );

  Map<String, dynamic> toJson() => {
        'email': email,
        'nickname': nickname,
        'password': password,
      };
}

/// 账号 + 登录态存储。
///
/// 配置了 `--dart-define=API_BASE_URL=...` 时走后端鉴权（scrypt 密码哈希 + Bearer token）；
/// 未配置时退回本地账号，保证离线也能进 App。
class AuthStore extends ChangeNotifier {
  static const String _kAccounts = 'auth_accounts';
  static const String _kLoggedInEmail = 'auth_logged_in_email';

  final List<LocalAccount> _accounts = [];
  String? _loggedInEmail;
  String? _token;
  AuthUser? _remoteUser;
  static const String _kRemoteUser = 'auth_remote_user';
  AuthRemoteService? _remote;
  String? _lastError;

  List<LocalAccount> get accounts => List.unmodifiable(_accounts);
  LocalAccount? get currentAccount {
    if (_loggedInEmail == null) return null;
    for (final a in _accounts) {
      if (a.email == _loggedInEmail) return a;
    }
    return null;
  }

  /// 后端登录下发的 token
  String? get token => _token;

  /// 云同步用的远端服务（登录后才可用）
  AuthRemoteService? get remoteService => _remote;

  /// 后端返回的当前用户；离线模式为 null
  AuthUser? get remoteUser => _remoteUser;

  /// 是否已接入后端
  bool get usingBackend => ApiConfig.hasBackend;

  /// 最近一次失败原因（供登录页展示）
  String? get lastError => _lastError;

  /// 当前展示用昵称：优先后端用户
  String get displayName =>
      _remoteUser?.nickname ?? currentAccount?.nickname ?? '';

  bool get isLoggedIn => _loggedInEmail != null;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _tokens = TokenStore(prefs);
    _remote = AuthRemoteService(tokens: _tokens!);
    try {
      _accounts
        ..clear()
        ..addAll(_decodeList(prefs.getString(_kAccounts)).map((e) => LocalAccount.fromJson(e)));
    } catch (_) {
      _accounts.clear();
    }
    _loggedInEmail = prefs.getString(_kLoggedInEmail);
    _token = prefs.getString('auth_token');
    // 先用上次缓存的资料顶上，界面不会闪成“未登录”，随后再静默刷新
    final cachedRemote = prefs.getString(_kRemoteUser);
    if (cachedRemote != null && cachedRemote.isNotEmpty) {
      try {
        _remoteUser = AuthUser.fromJson(
          (jsonDecode(cachedRemote) as Map).cast<String, dynamic>(),
        );
      } catch (_) {
        _remoteUser = null;
      }
    }
    notifyListeners();

    // 有 token 就静默刷新一次用户信息，失败不打断启动
    if (ApiConfig.hasBackend && _token != null && _token!.isNotEmpty) {
      try {
        _remoteUser = await _remote!.fetchCurrentUser();
        _loggedInEmail ??= _remoteUser?.email;
        await _persistRemoteUser(_remoteUser);
        notifyListeners();
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          await _tokens?.clearToken();
          _token = null;
        }
      } catch (_) {}
    }
  }

  TokenStore? _tokens;

  /// 手动刷新当前用户（粉丝数、黄V状态会变，页面下拉/刷新按钮调它）
  Future<void> refreshRemoteUser() async {
    if (!ApiConfig.hasBackend || _token == null || _token!.isEmpty) return;
    try {
      _remoteUser = await _remote!.fetchCurrentUser();
      await _persistRemoteUser(_remoteUser);
      notifyListeners();
    } on ApiException catch (e) {
      _lastError = e.message;
    } catch (_) {}
  }

  /// 申请黄V资深创作者
  Future<String?> applyCreator() async {
    if (!ApiConfig.hasBackend) return '当前是本地模式，接上服务器才能申请';
    try {
      await _remote!.applyCreator();
      await refreshRemoteUser();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } catch (_) {
      return '网络不太稳，稍后再试';
    }
  }

  /// 注册：接入后端时由服务端校验邮箱唯一并做密码哈希。
  Future<bool> register({
    required String email,
    required String nickname,
    required String password,
    String? inviteCode,
  }) async {
    _lastError = null;
    if (ApiConfig.hasBackend) {
      try {
        final service = _remote ?? AuthRemoteService(tokens: TokenStore(await SharedPreferences.getInstance()));
        _remote = service;
        final user = await service.register(
          email: email,
          nickname: nickname,
          password: password,
          inviteCode: inviteCode,
        );
        await applyRemoteSession(service, user);
        await _setLoggedIn(user.email);
        notifyListeners();
        return true;
      } on ApiException catch (e) {
        if (e.statusCode != 0) {
          // 服务端明确拒绝（邮箱已被占用等），照实返回
          _lastError = e.message;
          return false;
        }
        // 网络不可达：就地转离线，注册落到本机
        ApiConfig.markUnreachable();
        debugPrint('[AuthStore] 后端不可达，注册转本地：${e.message}');
      }
    }

    // —— 离线兜底 ——
    if (_accounts.any((a) => a.email == email)) return false;
    _accounts.add(LocalAccount(email: email, nickname: nickname, password: password));
    await _persistAccounts();
    await _setLoggedIn(email);
    notifyListeners();
    return true;
  }

  /// 登录：接入后端时走服务端校验。
  Future<bool> login({required String email, required String password}) async {
    _lastError = null;
    if (ApiConfig.hasBackend) {
      try {
        final service = _remote ?? AuthRemoteService(tokens: TokenStore(await SharedPreferences.getInstance()));
        _remote = service;
        final user = await service.login(email: email, password: password);
        await applyRemoteSession(service, user);
        await _setLoggedIn(user.email);
        notifyListeners();
        return true;
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          _lastError = e.message;
          return false;
        }
        if (e.statusCode != 0) {
          _lastError = e.message;
          rethrow;
        }
        // 网络不可达：优先用本机账号登录
        ApiConfig.markUnreachable();
        debugPrint('[AuthStore] 后端不可达，登录转本地：${e.message}');
      }
    }

    final match = _accounts.where((a) => a.email == email).toList();
    if (match.isEmpty || match.first.password != password) return false;
    await _setLoggedIn(email);
    notifyListeners();
    return true;
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kLoggedInEmail);
    await prefs.remove('auth_token');
    _loggedInEmail = null;
    _token = null;
    _remoteUser = null;
    await _persistRemoteUser(null);
    notifyListeners();
  }

  /// 远程登录/注册成功后写入会话（token 已由 service 落盘）。
  Future<void> applyRemoteSession(
    AuthRemoteService service,
    AuthUser user,
  ) async {
    _remote = service;
    _remoteUser = user;
    _loggedInEmail = user.email;
    _token = service.tokens.token;
    await _persistRemoteUser(user);
  }

  Future<void> _persistRemoteUser(AuthUser? user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (user == null) {
        await prefs.remove(_kRemoteUser);
      } else {
        await prefs.setString(_kRemoteUser, jsonEncode(user.toJson()));
      }
    } catch (_) {}
  }

  /// 改密码：成功后服务端会下发新 token，本地一并换掉
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    if (!ApiConfig.hasBackend) {
      throw const ApiException(0, 'OFFLINE', '当前是离线模式，改不了密码');
    }
    final service = _remote;
    if (service == null) {
      throw const ApiException(0, 'OFFLINE', '还没登录服务器账号，先重新登录');
    }
    await service.changePassword(oldPassword: oldPassword, newPassword: newPassword);
    _token = service.tokens.token;
  }

  /// 把资料改动同步到服务端（昵称 / 简介 / 头像网络地址）。
  Future<bool> updateRemoteProfile({
    String? nickname,
    String? bio,
    String? avatar,
    String? cover,
  }) async {
    if (!ApiConfig.hasBackend) return false;
    final service = _remote;
    if (service == null) return false;
    try {
      _remoteUser = await service.updateProfile(
        nickname: nickname,
        bio: bio,
        avatar: avatar,
        cover: cover,
      );
      await _persistRemoteUser(_remoteUser);
      notifyListeners();
      return true;
    } on ApiException catch (e) {
      _lastError = e.message;
      debugPrint('[AuthStore] 资料同步失败：${e.message}');
      return false;
    }
  }

  Future<void> _setLoggedIn(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLoggedInEmail, email);
    _loggedInEmail = email;
  }

  Future<void> _persistAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kAccounts,
      Uri.encodeComponent(jsonEncode(_accounts.map((e) => e.toJson()).toList())),
    );
  }

  List<Map<String, dynamic>> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = Uri.decodeComponent(raw);
      final list = jsonDecode(decoded) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }
}
