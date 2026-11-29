import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// 后端 API 配置。
///
/// 构建时通过 dart-define 注入服务地址，例如：
///   flutter build apk --dart-define=API_BASE_URL=http://192.168.1.3:8787
/// 留空则退回纯本地模式（账号与数据只存本机）。
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// 注册接口：POST，请求体 { email, nickname, password }
  static const String registerPath = '/auth/register';

  /// 登录接口：POST，请求体 { email, password }；成功返回 token 与用户信息
  static const String loginPath = '/auth/login';

  /// 当前用户信息接口：GET，请求头携带 Authorization: Bearer <token>
  static const String mePath = '/auth/me';

  /// 是否已配置后端地址
  static bool get hasBackend => baseUrl.trim().isNotEmpty;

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

  const AuthUser({
    required this.userId,
    required this.email,
    required this.nickname,
    this.bio,
    this.avatar,
  });

  factory AuthUser.fromJson(Map<String, dynamic> json) => AuthUser(
        userId: json['userId']?.toString() ?? json['id']?.toString() ?? '',
        email: json['email'] as String,
        nickname: json['nickname'] as String,
        bio: json['bio'] as String?,
        avatar: json['avatar'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'email': email,
        'nickname': nickname,
        if (bio != null) 'bio': bio,
        if (avatar != null) 'avatar': avatar,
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

  /// 注册：邮箱、昵称、密码；成功后保存 token 并返回用户。
  Future<AuthUser> register({
    required String email,
    required String nickname,
    required String password,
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
      return AuthUser.fromJson(_decode(res));
    });
  }

  /// 退出登录：清除本地 token。
  Future<void> logout() => tokens.clearToken();

  /// 更新资料：昵称 / 简介 / 头像（头像传上传后的网络地址）。
  Future<AuthUser> updateProfile({
    String? nickname,
    String? bio,
    String? avatar,
  }) {
    return _guard(() async {
      final body = <String, dynamic>{
        if (nickname != null) 'nickname': nickname,
        if (bio != null) 'bio': bio,
        if (avatar != null) 'avatar': avatar,
      };
      final res = await _client
          .patch(
            ApiConfig.url('/auth/profile'),
            headers: _headers(),
            body: jsonEncode(body),
          )
          .timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) _throwFor(res);
      return AuthUser.fromJson(_decode(res));
    });
  }
}
