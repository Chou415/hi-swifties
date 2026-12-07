import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_api.dart';

/// 统一的后端访问入口。
///
/// - 只有配置了 `API_BASE_URL` 才启用（`ApiConfig.hasBackend`）
/// - token 由 main() 注入的 [tokenProvider] 提供，避免各 store 反复传参
/// - 所有失败统一抛 [ApiException]，由上层决定是否退回本地数据
class ApiClient {
  ApiClient._();

  static final ApiClient instance = ApiClient._();

  final http.Client _client = http.Client();
  static const Duration _timeout = Duration(seconds: 20);

  /// 手填地址失效时只回退一次，避免无限重试
  bool _healedBase = false;

  /// 由 main() 注入：() => auth.token
  String? Function()? tokenProvider;

  bool get online => ApiConfig.hasBackend;

  String? get token => tokenProvider?.call();

  Map<String, String> get _headers => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if ((token ?? '').isNotEmpty) 'Authorization': 'Bearer $token',
      };

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final params = <String, String>{};
    query?.forEach((k, v) {
      if (v == null) return;
      final s = '$v';
      if (s.isNotEmpty) params[k] = s;
    });
    return ApiConfig.url(path).replace(queryParameters: params.isEmpty ? null : params);
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _client.get(_uri(path, query), headers: _headers));

  Future<dynamic> post(String path, [Object? body, Duration? timeout]) => _send(
        () => _client.post(
          _uri(path),
          headers: _headers,
          body: jsonEncode(body ?? const <String, dynamic>{}),
        ),
        timeout: timeout,
      );

  Future<dynamic> patch(String path, [Object? body]) => _send(
        () => _client.patch(
          _uri(path),
          headers: _headers,
          body: jsonEncode(body ?? const <String, dynamic>{}),
        ),
      );

  Future<dynamic> delete(String path) =>
      _send(() => _client.delete(_uri(path), headers: _headers));

  Future<dynamic> _send(
    Future<http.Response> Function() run, {
    Duration? timeout,
  }) async {
    late final http.Response res;
    try {
      res = await run().timeout(timeout ?? _timeout);
    } on TimeoutException {
      // 手机上残留的手填地址（旧服务器）会一直等到超时：自动清掉并改用内置地址重试
      if (!_healedBase && ApiConfig.hasRuntimeOverride) {
        _healedBase = true;
        await ApiConfig.saveRuntimeBase('');
        return _send(run, timeout: timeout);
      }
      throw const ApiException(0, 'TIMEOUT', '连接服务器超时，请检查网络');
    } on ApiException {
      rethrow;
    } catch (e) {
      // 连不上多半也是旧地址残留，同样回退一次
      if (!_healedBase && ApiConfig.hasRuntimeOverride) {
        _healedBase = true;
        await ApiConfig.saveRuntimeBase('');
        return _send(run, timeout: timeout);
      }
      throw ApiException(0, 'NETWORK_ERROR', '无法连接服务器：$e');
    }

    final raw = utf8.decode(res.bodyBytes);
    dynamic data;
    if (raw.isNotEmpty) {
      try {
        data = jsonDecode(raw);
      } catch (_) {
        data = null;
      }
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      final map = data is Map ? data : const {};
      throw ApiException(
        res.statusCode,
        map['code']?.toString() ?? 'HTTP_${res.statusCode}',
        map['message']?.toString() ?? '请求失败（${res.statusCode}）',
      );
    }
    return data;
  }
}
