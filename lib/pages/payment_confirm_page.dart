import 'dart:async';

import 'package:flutter/material.dart';

import '../data/api_client.dart';
import '../data/payment_api.dart';
import '../main.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

/// 确认支付页（待支付）：订单摘要 + 支付宝付款方式 + 确认支付按钮
///
/// 这一页就是签约审核要的「支付页截图」：展示支付宝付款方式并等待用户去支付，
/// 不是支付成功页。
class PaymentConfirmPage extends StatefulWidget {
  final PaySku item;

  const PaymentConfirmPage({super.key, required this.item});

  @override
  State<PaymentConfirmPage> createState() => _PaymentConfirmPageState();
}

enum _Stage { idle, creating, jumping, waiting, paid, failed }

class _PaymentConfirmPageState extends State<PaymentConfirmPage> {
  _Stage _stage = _Stage.idle;
  String _tip = '';
  String? _outTradeNo;
  String? _error;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ListenableProvider.of(context).auth;
    final nickname = auth.remoteUser?.nickname ?? auth.currentAccount?.email ?? '未登录';
    final busy = _stage == _Stage.creating || _stage == _Stage.jumping || _stage == _Stage.waiting;

    return Scaffold(
      appBar: AppBar(title: const Text('确认支付')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          _OrderCard(item: widget.item, nickname: nickname),
          const SizedBox(height: AppSpacing.gapCard),
          const _PayMethodCard(),
          const SizedBox(height: AppSpacing.gapCard),
          if (_stage != _Stage.idle) _StatusCard(stage: _stage, tip: _tip, detail: _error),
          if (_stage != _Stage.idle) const SizedBox(height: AppSpacing.gapCard),
          _SafetyNote(),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: SizedBox(
          height: 50,
          child: FilledButton(
            onPressed: busy || _stage == _Stage.paid ? null : _pay,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
              ),
            ),
            child: Text(
              _stage == _Stage.paid
                  ? '已支付'
                  : (_stage == _Stage.waiting ? '等待支付结果…' : '确认支付 ${widget.item.priceLabel}'),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pay() async {
    if (_stage == _Stage.paid) return;

    if (!ApiClient.instance.online) {
      _snack('支付服务还没接通服务器，请先在「服务器设置」里填好后端地址');
      return;
    }
    if ((ApiClient.instance.token ?? '').isEmpty) {
      _snack('请先登录再购买');
      return;
    }

    setState(() {
      _stage = _Stage.creating;
      _error = null;
      _tip = '正在创建订单…';
    });

    PayOrder order;
    try {
      order = await PaymentApi.create(widget.item.sku);
    } catch (e) {
      setState(() {
        _stage = _Stage.failed;
        _error = '$e';
        _tip = '下单失败，请稍后再试';
      });
      return;
    }

    _outTradeNo = order.outTradeNo;
    setState(() {
      _stage = _Stage.jumping;
      _tip = order.isSandbox
          ? '正在唤起支付宝（沙箱环境需要装沙箱版支付宝）…'
          : '正在唤起支付宝…';
    });

    final launched = await PaymentApi.launchAlipay(order.orderStr, sandbox: order.isSandbox);
    if (!mounted) return;

    if (!launched) {
      setState(() {
        _stage = _Stage.failed;
        _error = '没有找到支付宝客户端';
        _tip = '请先安装支付宝 App，或用手机扫码在另一台设备完成支付';
      });
      return;
    }

    setState(() {
      _stage = _Stage.waiting;
      _tip = '订单 ${order.outTradeNo} 已提交，请在支付宝内完成付款';
    });
    _startPolling();
  }

  void _startPolling() {
    _poll?.cancel();
    var ticks = 0;
    _poll = Timer.periodic(const Duration(seconds: 3), (timer) async {
      ticks += 1;
      final no = _outTradeNo;
      if (no == null || !mounted) {
        timer.cancel();
        return;
      }
      try {
        final status = await PaymentApi.status(no);
        if (!mounted) return;
        if (status == 'TRADE_SUCCESS' || status == 'SUCCESS' || status == 'PAID') {
          timer.cancel();
          setState(() {
            _stage = _Stage.paid;
            _tip = '支付成功，权益已发放到当前账号';
          });
          return;
        }
        if (status == 'CLOSED' || status == 'FAILED') {
          timer.cancel();
          setState(() {
            _stage = _Stage.failed;
            _tip = '订单已关闭，可重新发起支付';
          });
        }
      } catch (e) {
        debugPrint('[pay] 查单失败：$e');
      }
      if (ticks >= 20) {
        timer.cancel();
        if (!mounted) return;
        setState(() {
          _stage = _Stage.waiting;
          _tip = '还没收到支付结果，稍后可在订单里查看，或重新发起支付';
        });
      }
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _OrderCard extends StatelessWidget {
  final PaySku item;
  final String nickname;

  const _OrderCard({required this.item, required this.nickname});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        boxShadow: AppSpacing.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(item.title, style: AppTextStyles.titleCardStyle(context)),
          const SizedBox(height: 6),
          Text(item.subtitle, style: AppTextStyles.captionStyle(context)),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text(
                '应付金额',
                style: TextStyle(color: AppColors.textHint, fontSize: 13),
              ),
              const SizedBox(width: 8),
              Text(
                item.priceLabel,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  height: 1,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: AppColors.divider),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('购买账号', style: AppTextStyles.captionStyle(context)),
              const Spacer(),
              Text(nickname, style: AppTextStyles.captionStyle(context)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('商品说明', style: AppTextStyles.captionStyle(context)),
              const Spacer(),
              Flexible(
                child: Text(
                  item.subject,
                  textAlign: TextAlign.right,
                  style: AppTextStyles.captionStyle(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 支付宝付款方式（单选，当前唯一可用）
class _PayMethodCard extends StatelessWidget {
  const _PayMethodCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Row(
              children: [
                Text('支付方式', style: AppTextStyles.titleCardStyle(context)),
                const Spacer(),
                Text('安全支付', style: AppTextStyles.captionStyle(context)),
              ],
            ),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            leading: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF1677FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                '支',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            title: const Text(
              '支付宝',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '推荐已安装支付宝的用户使用，跳转后完成付款',
              style: AppTextStyles.captionStyle(context),
            ),
            trailing: const Icon(Icons.radio_button_checked, color: AppColors.primary),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }
}

class _StatusCard extends StatelessWidget {
  final _Stage stage;
  final String tip;
  final String? detail;

  const _StatusCard({required this.stage, required this.tip, this.detail});

  @override
  Widget build(BuildContext context) {
    final isPaid = stage == _Stage.paid;
    final isFailed = stage == _Stage.failed;
    final color = isPaid
        ? const Color(0xFF2F9E75)
        : (isFailed ? const Color(0xFFC0392B) : AppColors.textSecondary);
    final icon = isPaid
        ? Icons.check_circle_outline
        : (isFailed ? Icons.error_outline : Icons.hourglass_bottom);

    return Container(
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tip,
                  style: AppTextStyles.captionStyle(context).copyWith(color: color, height: 1.5),
                ),
                if (detail != null && detail!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    detail!.trim(),
                    style: AppTextStyles.captionStyle(context).copyWith(height: 1.5),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SafetyNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Text(
      '本页仅用于 App 内会员与虚拟权益购买，支付由支付宝提供；'
      '不会向任何第三方泄露你的账号信息。',
      style: AppTextStyles.captionStyle(context).copyWith(height: 1.6),
    );
  }
}
