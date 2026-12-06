import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../data/api_client.dart';

/// 用当前网络的公网 IP 反查归属地，给个人主页显示真实「IP 属地」。
///
/// 只取省/市级，不精确定位；结果缓存 24 小时，失败就沿用上次的值。
class IpLocation {
  IpLocation._();

  static const String _cityKey = 'ip_city_v1';
  static const String _timeKey = 'ip_city_v1_at';

  /// 最近一次解析到的城市，空串表示还没拿到
  static String city = '';

  /// 缓存 30 分钟：换个城市/换张卡，半小时内也会刷新，不用重启 App
  static const Duration _ttl = Duration(minutes: 30);

  static Future<String> resolve({bool force = false}) async {
    SharedPreferences? sp;
    try {
      sp = await SharedPreferences.getInstance();
      final saved = (sp.getString(_cityKey) ?? '').trim();
      final at = sp.getInt(_timeKey) ?? 0;
      final fresh = DateTime.now().millisecondsSinceEpoch - at < _ttl.inMilliseconds;
      if (!force && saved.isNotEmpty && fresh) {
        city = saved;
        return city;
      }
    } catch (_) {}

    var name = '';

    // 1) 优先走自家后端：它能看到真实客户端 IP，也避开了浏览器的跨域限制
    if (ApiClient.instance.online) {
      try {
        final data = await ApiClient.instance.get('/api/ip');
        final province = (data['province'] ?? '').toString().trim();
        final c = (data['city'] ?? '').toString().trim();
        name = _clean(province.isNotEmpty ? province : c);
      } catch (_) {}
    }

    // 2) 后端没拿到就直连公共接口兜底
    if (name.isEmpty) {
      try {
        final res = await http.get(
          Uri.parse('https://api.vore.top/api/IPdata'),
          headers: const {'Accept': 'application/json'},
        ).timeout(const Duration(seconds: 8));
        name = _pick(jsonDecode(utf8.decode(res.bodyBytes)));
      } catch (_) {}
    }

    if (name.isNotEmpty && !_junk(name)) {
      city = name;
      try {
        await sp?.setString(_cityKey, name);
        await sp?.setInt(_timeKey, DateTime.now().millisecondsSinceEpoch);
      } catch (_) {}
    }
    return city;
  }

  /// 有些接口在 4G / 内网下会吐「基站」「局域网」这类没意义的值，宁可显示 —
  static bool _junk(String s) {
    const bad = ['基站', '局域网', '内网', '本机', '未知', '保留'];
    return bad.any((b) => s.contains(b));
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
