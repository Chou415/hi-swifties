import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// 用当前网络的公网 IP 反查归属地，给个人主页显示真实「IP 属地」。
///
/// 只取省/市级，不精确定位；结果缓存 24 小时，失败就沿用上次的值。
class IpLocation {
  IpLocation._();

  static const String _cityKey = 'ip_city_v1';
  static const String _timeKey = 'ip_city_v1_at';

  /// 最近一次解析到的城市，空串表示还没拿到
  static String city = '';

  static Future<String> resolve({bool force = false}) async {
    try {
      final sp = await SharedPreferences.getInstance();
      final saved = (sp.getString(_cityKey) ?? '').trim();
      final at = sp.getInt(_timeKey) ?? 0;
      final fresh =
          DateTime.now().millisecondsSinceEpoch - at < 24 * 3600 * 1000;
      if (!force && saved.isNotEmpty && fresh) {
        city = saved;
        return city;
      }

      final res = await http.get(
        Uri.parse('https://api.vore.top/api/IPdata'),
        headers: const {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 8));

      final body = jsonDecode(utf8.decode(res.bodyBytes));
      final name = _pick(body);
      if (name.isNotEmpty) {
        city = name;
        await sp.setString(_cityKey, name);
        await sp.setInt(_timeKey, DateTime.now().millisecondsSinceEpoch);
      }
    } catch (_) {
      // 没网、被拦截、接口挂了都走这里：保留上次缓存
    }
    return city;
  }

  /// 从接口返回里挑一个最合适的城市名，去掉「市/省」后缀
  static String _pick(Object? body) {
    if (body is! Map) return '';
    final ad = body['adcode'];
    if (ad is Map) {
      final c = (ad['c'] ?? '').toString().trim();
      if (c.isNotEmpty) return _clean(c);
    }
    final detail = body['detail'];
    if (detail is Map) {
      final c = (detail['city'] ?? '').toString().trim();
      if (c.isNotEmpty) return _clean(c);
    }
    final ipdata = body['ipdata'];
    if (ipdata is Map) {
      final c = (ipdata['info1'] ?? '').toString().trim();
      if (c.isNotEmpty) return _clean(c);
    }
    return '';
  }

  static String _clean(String raw) {
    var s = raw;
    for (final suffix in const ['特别行政区', '自治区', '省', '市']) {
      if (s.endsWith(suffix) && s.length > suffix.length) {
        s = s.substring(0, s.length - suffix.length);
        break;
      }
    }
    return s.trim();
  }
}
