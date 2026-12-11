import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api_client.dart';

/// 一个可购买的付费商品（服务端定价，客户端只传 sku）
class PaySku {
  final String sku;
  final String subject;
  final String amount; // 元，两位小数字符串
  final String? grant; // 权益标识，如 member:30d
  final String title; // 展示用短标题
  final String subtitle; // 展示用副标题

  const PaySku({
    required this.sku,
    required this.subject,
    required this.amount,
    this.grant,
    required this.title,
    required this.subtitle,
  });

  String get priceLabel => '¥$amount';
}

/// 支付宝 App 支付客户端封装。
///
/// - 目录、下单、查单全部走服务端 `/api/pay/**`，金额以服务端为准；
/// - 服务端不可达时，会员页仍展示本地兜底目录，保证页面可浏览；
/// - 唤起支付宝用官方 `alipays://` 跳转协议，不依赖任何第三方插件。
class PaymentApi {
  PaymentApi._();

  /// 与服务端 `server/payment/catalog.js` 保持一致的兜底目录
  static const List<PaySku> fallbackSkus = [
    PaySku(
      sku: 'member_year',
      subject: 'Hi, Swifties 会员·年卡',
      amount: '88.00',
      grant: 'member:365d',
      title: '会员年卡',
      subtitle: '365 天全站会员权益，折合每月 ¥7.3',
    ),
    PaySku(
      sku: 'member_month',
      subject: 'Hi, Swifties 会员·月卡',
      amount: '12.00',
      grant: 'member:30d',
      title: '会员月卡',
      subtitle: '30 天全站会员权益，先试一个月',
    ),
    PaySku(
      sku: 'points_600',
      subject: 'Swifties 积分包 600 分',
      amount: '6.00',
      grant: 'points:600',
      title: '积分包 600 分',
      subtitle: '兑换装扮、参与活动，积分立刻到账',
    ),
    PaySku(
      sku: 'theme_pink',
      subject: '主页装扮·樱花粉主题',
      amount: '18.00',
      grant: 'theme:pink',
      title: '樱花粉主页装扮',
      subtitle: '永久解锁个人主页樱花粉主题皮肤',
    ),
    PaySku(
      sku: 'group_ticket',
      subject: 'TaylorX 拼团券',
      amount: '9.90',
      grant: 'groupbuy:ticket',
      title: 'TaylorX 拼团券',
      subtitle: '抵扣官方代购拼团运费，长期有效',
    ),
  ];

  static String _titleOf(String sku, String subject) {
    for (final item in fallbackSkus) {
      if (item.sku == sku) return item.title;
    }
    return subject;
  }

  static String _subtitleOf(String sku) {
    for (final item in fallbackSkus) {
      if (item.sku == sku) return item.subtitle;
    }
    return '会员与虚拟权益';
  }

  /// 拉取在售目录；后端不可达或结构异常时退回本地兜底目录
  static Future<List<PaySku>> fetchCatalog() async {
    if (!ApiClient.instance.online) return fallbackSkus;
    try {
      final raw = await ApiClient.instance.get('/api/pay/catalog');
      final items = (raw is Map && raw['items'] is List) ? raw['items'] as List : const [];
      final result = <PaySku>[];
      for (final item in items) {
        if (item is! Map) continue;
        final sku = '${item['sku'] ?? ''}'.trim();
        if (sku.isEmpty) continue;
        final subject = '${item['subject'] ?? ''}'.trim();
        final amount = '${item['amount'] ?? ''}'.trim();
        if (subject.isEmpty || amount.isEmpty) continue;
        result.add(PaySku(
          sku: sku,
          subject: subject,
          amount: amount,
          grant: item['grant'] == null ? null : '${item['grant']}',
          title: _titleOf(sku, subject),
          subtitle: _subtitleOf(sku),
        ));
      }
      if (result.isEmpty) return fallbackSkus;
      return result;
    } catch (e) {
      debugPrint('[pay] 目录拉取失败，使用本地兜底：$e');
      return fallbackSkus;
    }
  }

  /// 下单：服务端签名后返回 orderStr（客户端不需要私钥）
  static Future<PayOrder> create(String sku) async {
    final raw = await ApiClient.instance.post('/api/pay/alipay/create', {'sku': sku});
    if (raw is! Map) throw const PayException('下单返回结构异常');
    final orderStr = '${raw['orderStr'] ?? ''}';
    final outTradeNo = '${raw['outTradeNo'] ?? ''}';
    if (orderStr.isEmpty || outTradeNo.isEmpty) throw const PayException('下单返回缺少必要字段');
    return PayOrder(
      outTradeNo: outTradeNo,
      orderStr: orderStr,
      subject: '${raw['subject'] ?? ''}',
      totalAmount: '${raw['totalAmount'] ?? ''}',
      mode: '${raw['mode'] ?? ''}',
    );
  }

  /// 查单：服务端会顺手向支付宝网关核对一笔待支付订单
  static Future<String> status(String outTradeNo) async {
    final raw = await ApiClient.instance.get(
      '/api/pay/alipay/status',
      query: {'outTradeNo': outTradeNo},
    );
    if (raw is Map) return '${raw['status'] ?? 'UNKNOWN'}';
    return 'UNKNOWN';
  }

  /// 原生支付宝 SDK 通道（Android 端 MainActivity 用官方 PayTask 调起收银台）。
  /// 支付结果以服务端查单/异步通知为准，这里只负责成功唤起。
  static const MethodChannel _nativeChannel = MethodChannel('hi_swifties/native');

  /// 唤起支付宝收银台。
  ///
  /// 优先走官方支付宝 SDK（APP 支付 orderStr 的标准调起方式）；
  /// 原生通道不可用（如 iOS / 旧包）时退回 alipays:// scheme。
  /// 沙箱订单要装沙箱版支付宝，正式订单装正式版。
  static Future<bool> launchAlipay(String orderStr, {bool sandbox = false}) async {
    if (!sandbox) {
      try {
        final ok = await _nativeChannel.invokeMethod<bool>(
          'alipayPay',
          <String, dynamic>{'orderStr': orderStr},
        );
        if (ok == true) return true;
      } on MissingPluginException {
        // 非 Android 或旧原生层，走下面的 scheme 兜底
      } catch (e) {
        debugPrint('[pay] 原生 SDK 唤起失败，退回 scheme：$e');
      }
    }

    final encoded = Uri.encodeComponent(orderStr);
    final candidates = <String>[
      if (sandbox) 'alipayssandbox://platformapi/startapp?appId=20000067&url=$encoded',
      'alipays://platformapi/startapp?appId=20000067&url=$encoded',
    ];
    for (final target in candidates) {
      try {
        final ok = await launchUrl(
          Uri.parse(target),
          mode: LaunchMode.externalApplication,
        );
        if (ok) return true;
      } catch (e) {
        debugPrint('[pay] 唤起支付宝失败（$target）：$e');
      }
    }
    return false;
  }
}

class PayOrder {
  final String outTradeNo;
  final String orderStr;
  final String subject;
  final String totalAmount;
  final String mode; // sandbox / production

  const PayOrder({
    required this.outTradeNo,
    required this.orderStr,
    required this.subject,
    required this.totalAmount,
    required this.mode,
  });

  bool get isSandbox => mode.contains('sandbox');
}

class PayException implements Exception {
  final String message;
  const PayException(this.message);

  @override
  String toString() => message;
}
