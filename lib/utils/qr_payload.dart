/// 二维码内容的生成与解析。
///
/// 二维码里放一个公网可打开的链接（微信 / 系统相机扫码也能识别），
/// 链接带 `?sid=Swiftie号`；App 内扫码时解析出 sid，直接搜人加好友。
class QrPayload {
  QrPayload._();

  /// 线上站点根地址（与 ApiConfig.productionBase 保持一致）
  static const String webBase =
      'https://hi-swifties.43-134-216-151.sslip.io';

  /// 生成「我的二维码」内容：公网链接 + Swiftie 号
  static String build(String sid) => '$webBase/u/?sid=$sid';

  /// 从任意扫码文本里解析 Swiftie 号；解析不出返回 null。
  static String? parse(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;

    // 1) 标准 URL：优先 query 里的 sid / id
    final uri = Uri.tryParse(text);
    if (uri != null && uri.hasScheme) {
      final q = uri.queryParameters['sid'] ?? uri.queryParameters['id'];
      final qsid = _digits(q);
      if (qsid != null) return qsid;
      // 路径段里的纯数字，如 /u/55066267
      for (final seg in uri.pathSegments) {
        final d = _digits(seg);
        if (d != null) return d;
      }
    }

    // 2) 自定义协议 swifties://user/55066267 或 swifties:user:55066267
    final mScheme = RegExp(
      r'swifties(?:s)?://user/(\d{5,12})|swifties:user:(\d{5,12})',
      caseSensitive: false,
    ).firstMatch(text);
    if (mScheme != null) {
      return mScheme.group(1) ?? mScheme.group(2);
    }

    // 3) 文本里显式标注「Swiftie 号 55066267 / sid=...」
    final mLabel = RegExp(
      r'(?:swiftie\s*号|swiftie号|sid|id)\s*[:：=\s]\s*(\d{5,12})',
      caseSensitive: false,
    ).firstMatch(text);
    if (mLabel != null) return mLabel.group(1);

    // 4) 整段就是一个 5-12 位数字号
    if (RegExp(r'^\d{5,12}$').hasMatch(text)) return text;

    return null;
  }

  static String? _digits(String? v) {
    if (v == null) return null;
    final t = v.trim();
    return RegExp(r'^\d{5,12}$').hasMatch(t) ? t : null;
  }
}
