import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// 后端 API 配置。
///
/// 构建时通过 dart-define 注入服务地址，例如：
///   flutter build apk --dart-define=API_BASE_URL=http://192.168.1.3:8787
///
/// 编译期没有注入时不再退回纯本地模式，而是使用下面的正式服务器地址兜底——
/// 2.9.11 就是因为漏了 dart-define，整包变成纯本地，用户帖子全空。
/// 想跑本地后端请在 App 内手填地址，或显式传 dart-define 覆盖。
class ApiConfig {
  /// 正式后端地址：编译期兜底用。
  static const String productionBase =
      'https://api.hiswifties.cn';

  /// 编译期注入的地址（APK 用）
  static const String _envBase = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: productionBase,
  );

  /// 运行时在 App 内设置的地址（安卓连自己电脑上的后端），优先级最高。
  static String _runtimeBase = '';
  static const String _prefKey = 'api_base_url';

  /// 启动时读一次用户填过的服务器地址
  static Future<void> loadRuntimeBase() async {
    try {
      final sp = await SharedPreferences.getInstance();
      _runtimeBase = (sp.getString(_prefKey) ?? '').trim();
    } catch (_) {
      _runtimeBase = '';
    }
  }

  /// 保存并立刻重新探测；传空字符串表示恢复默认
  static Future<bool> saveRuntimeBase(String value) async {
    final v = value.trim();
    _runtimeBase = v;
    try {
      final sp = await SharedPreferences.getInstance();
      if (v.isEmpty) {
        await sp.remove(_prefKey);
      } else {
        await sp.setString(_prefKey, v);
      }
    } catch (_) {}
    return probe();
  }

  /// 实际使用的后端地址。
  ///
  /// 优先级：App 内设置 → 编译期 `API_BASE_URL` → Web 端同源（`Uri.base.origin`）→ 空（纯本地）。
  static String get baseUrl {
    final runtime = _runtimeBase.trim();
    if (runtime.isNotEmpty) return runtime;
    // Web 端永远先用自己的同源地址，本地 flutter run 才不会误打到线上
    if (kIsWeb) return Uri.base.origin;
    final env = _envBase.trim();
    if (env.isNotEmpty) return env;
    return '';
  }

  /// App 内手动填过的地址（没有则为空），用于诊断提示
  static String get runtimeBase => _runtimeBase.trim();

  /// 编译期注入的默认地址，用于诊断提示与自动回退
  static String get envBase => _envBase.trim();

  /// 是否存在一个"会盖掉默认地址"的手填地址
  static bool get hasRuntimeOverride {
    final r = runtimeBase;
    return r.isNotEmpty && r != envBase;
  }

  /// 注册接口：POST，请求体 { email, nickname, password }
  static const String registerPath = '/auth/register';

  /// 登录接口：POST，请求体 { email, password }；成功返回 token 与用户信息
  static const String loginPath = '/auth/login';

  /// 当前用户信息接口：GET，请求头携带 Authorization: Bearer <token>
  static const String mePath = '/auth/me';

  /// 探测超时：手机连不上时不能干等
  static const Duration probeTimeout = Duration(seconds: 6);

  static bool _reachable = false;
  static String? probeError;

  /// 是否配置了后端地址（编译期决定）
  static bool get configured => baseUrl.trim().isNotEmpty;

  /// 配置了地址且探测可达，才真正走后端；否则一切数据留在本机
  static bool get hasBackend => configured && _reachable;

  /// 启动时探一次 /health：最多试 3 轮（每轮 6 秒），避免刚启动网络没起来
  /// 就被判成离线、帖子全空。
  static Future<bool> probe() async {
    if (!configured) return false;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final res = await http
            .get(Uri.parse('${baseUrl.trim()}/health'))
            .timeout(probeTimeout);
        if (res.statusCode >= 200 && res.statusCode < 500) {
          _reachable = true;
          probeError = null;
          return true;
        }
        probeError = 'HTTP ${res.statusCode}';
      } catch (e) {
        probeError = '$e';
      }
      if (attempt < 2) {
        await Future<void>.delayed(Duration(milliseconds: 500 + attempt * 700));
      }
    }
    _reachable = false;
    return false;
  }

  /// 运行中一旦出现网络级失败，就地转为离线，避免每个请求都等 15 秒
  static void markUnreachable() {
    _reachable = false;
  }

  static Uri url(String path) => Uri.parse('${baseUrl.trim()}$path');
}

/// 后端返回的业务错误
class ApiException implements Exception {
  final int statusCode;
  final String code;
  final String message;

  const ApiException(this.statusCode, this.code, this.message);

  @override
  String toString() => 'ApiException($statusCode, $code): $message';
}

/// 登录用户（后端返回的用户信息映射到本地模型）
class AuthUser {
  final String userId;
  final String email;
  final String nickname;
  final String? bio;
  final String? avatar;
  /// 个人主页封面图（http 地址，空表示用默认渐变）
  final String? cover;
  /// 黄V资深创作者（站长审核通过）
  final bool creator;
  /// none / pending / approved / rejected
  final String? creatorStatus;
  /// 粉丝数（后端按关注关系算）
  final int followers;

  const AuthUser({
    required this.userId,
    required this.email,
    required this.nickname,
    this.bio,
    this.avatar,
    this.cover,
    this.creator = false,
    this.creatorStatus,
    this.followers = 0,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
        userId: json['userId']?.toString() ?? json['id']?.toString() ?? '',
        email: json['email'] as String,
        nickname: json['nickname'] as String,
        bio: json['bio'] as String?,
        avatar: json['avatar'] as String?,
        cover: json['cover'] as String?,
        creator: json['creator'] == true,
        creatorStatus: json['creatorStatus']?.toString(),
        followers: (json['followers'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'email': email,
        'nickname': nickname,
        if (bio != null) 'bio': bio,
        if (avatar != null) 'avatar': avatar,
        if (cover != null) 'cover': cover,
        'creator': creator,
        if (creatorStatus != null) 'creatorStatus': creatorStatus,
        'followers': followers,
      };
}


/// 本地 token 持久化。
/// 登录成功后保存后端返回的 token；后续受保护接口在请求头带上它；
/// 退出登录时清除。
class TokenStore {
  static const String _key = 'auth_token';

  final SharedPreferences _prefs;
  TokenStore(this._prefs);

  String? get token => _prefs.getString(_key);

  Future<void> saveToken(String token) => _prefs.setString(_key, token);

  Future<void> clearToken() => _prefs.remove(_key);
}

/// 远程认证服务：对接 hi_swifties_server 的 /auth/* 接口。
class AuthRemoteService {
  final TokenStore tokens;
  final http.Client _client;
  static const Duration _timeout = Duration(seconds: 15);

  AuthRemoteService({required this.tokens, http.Client? client})
      : _client = client ?? http.Client();

  Map<String, String> _headers({bool json = true}) => {
        if (json) 'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (tokens.token != null) 'Authorization': 'Bearer ${tokens.token}',
      };

  Never _throwFor(http.Response res) {
    String code = 'UNKNOWN';
    String message = '请求失败（${res.statusCode}）';
    try {
      final body = jsonDecode(utf8.decode(res.bodyBytes));
      if (body is Map) {
        code = body['code']?.toString() ?? code;
        message = body['message']?.toString() ?? message;
      }
    } catch (_) {}
    throw ApiException(res.statusCode, code, message);
  }

  Map<String, dynamic> _decode(http.Response res) {
    final raw = utf8.decode(res.bodyBytes);
    final data = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw);
    if (data is Map<String, dynamic>) return data;
    return <String, dynamic>{};
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(0, 'TIMEOUT', '连接服务器超时，请检查网络');
    } catch (e) {
      throw ApiException(0, 'NETWORK_ERROR', '无法连接服务器：$e');
    }
  }

  /// 拉取账号云同步数据（积分/签到/收藏）；未上传过返回 null
  Future<Map<String, dynamic>?> fetchUserData() => _guard(() async {
        final res = await _client
            .get(ApiConfig.url('/api/user/data'), headers: _headers())
            .timeout(_timeout);
        if (res.statusCode >= 400) _throwFor(res);
        final data = _decode(res);
        final raw = data['data'];
        return raw is Map<String, dynamic> ? raw : null;
      });

  /// 上传账号云同步数据（服务端做并集合并）
  Future<void> pushUserData(Map<String, dynamic> payload) => _guard(() async {
        final res = await _client
            .post(
              ApiConfig.url('/api/user/data'),
              headers: _headers(),
              body: jsonEncode(payload),
            )
            .timeout(_timeout);
        if (res.statusCode >= 400) _throwFor(res);
      });

  /// 注册：邮箱、昵称、密码；成功后保存 token 并返回用户。
  /// [inviteCode] 为内测邀请码，一码一人，服务端校验后即作废。
  Future<AuthUser> register({
    required String email,
    required String nickname,
    required String password,
    String? inviteCode,
  }) {
    return _guard(() async {
      final res = await _client
          .post(
            ApiConfig.url(ApiConfig.registerPath),
            headers: _headers(),
            body: jsonEncode({
              'email': email,
              'nickname': nickname,
              'password': password,
              if (inviteCode != null && inviteCode.trim().isNotEmpty)
                'inviteCode': inviteCode.trim(),
            }),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      final data = _decode(res);
      final token = data['token']?.toString();
      if (token == null || token.isEmpty) {
        throw const ApiException(0, 'BAD_RESPONSE', '服务端未返回登录凭证');
      }
      await tokens.saveToken(token);
      return AuthUser.fromJson(
        (data['user'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
    });
  }

  /// 修改密码：校验旧密码，成功后服务端会换新 token（其它设备自动下线）
  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) {
    return _guard(() async {
      final res = await _client
          .post(
            ApiConfig.url('/auth/change-password'),
            headers: _headers(),
            body: jsonEncode({'oldPassword': oldPassword, 'newPassword': newPassword}),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      final data = _decode(res);
      final token = data['token']?.toString();
      if (token != null && token.isNotEmpty) await tokens.saveToken(token);
    });
  }

  /// 登录：邮箱 + 密码；成功后保存 token 并返回用户信息。
  Future<AuthUser> login({
    required String email,
    required String password,
  }) {
    return _guard(() async {
      final res = await _client
          .post(
            ApiConfig.url(ApiConfig.loginPath),
            headers: _headers(),
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      final data = _decode(res);
      final token = data['token']?.toString();
      if (token == null || token.isEmpty) {
        throw const ApiException(0, 'BAD_RESPONSE', '服务端未返回登录凭证');
      }
      await tokens.saveToken(token);
      return AuthUser.fromJson(
        (data['user'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
    });
  }

  /// 拉取当前登录用户；请求头携带 Authorization: Bearer <token>。
  Future<AuthUser> fetchCurrentUser() {
    return _guard(() async {
      final res = await _client
          .get(ApiConfig.url(ApiConfig.mePath), headers: _headers())
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      final data = _decode(res);
      return AuthUser.fromJson(
        (data['user'] as Map?)?.cast<String, dynamic>() ?? data,
      );
    });
  }

  /// 退出登录：清除本地 token。
  Future<void> logout() => tokens.clearToken();

  /// 更新资料：昵称 / 简介 / 头像（头像传上传后的网络地址）。
  Future<AuthUser> updateProfile({
    String? nickname,
    String? bio,
    String? avatar,
    String? cover,
  }) {
    return _guard(() async {
      final body = <String, dynamic>{
        if (nickname != null) 'nickname': nickname,
        if (bio != null) 'bio': bio,
        if (avatar != null) 'avatar': avatar,
        if (cover != null) 'cover': cover,
      };
      final res = await _client
          .patch(
            ApiConfig.url('/auth/profile'),
            headers: _headers(),
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      final data = _decode(res);
      return AuthUser.fromJson(
        (data['user'] as Map?)?.cast<String, dynamic>() ?? data,
      );
    });
  }

  /// 黄V创作者状态：粉丝数、门槛、当前状态
  Future<Map<String, dynamic>> creatorStatus() {
    return _guard(() async {
      final res = await _client
          .get(ApiConfig.url('/api/creator/me'), headers: _headers())
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      return _decode(res);
    });
  }

  /// 申请黄V资深创作者（粉丝满 200 才能提交）
  Future<Map<String, dynamic>> applyCreator() {
    return _guard(() async {
      final res = await _client
          .post(
            ApiConfig.url('/api/creator/apply'),
            headers: _headers(),
            body: '{}',
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      return _decode(res);
    });
  }
}
