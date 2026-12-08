import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

/// TaylorX 代购小店 · 宣传册页
/// 团长独立经营的正版专辑拼团代购，卡片式展示买前须知与联系方式。
class DaigouShopPage extends StatelessWidget {
  const DaigouShopPage({super.key});

  static const String wechat = 'tx16685119512';

  static const List<String> _rules = [
    '拼团内商品未特殊说明的均为全包价格（包含国际+国内邮费）。',
    '下单后请主动添加团长微信 tx16685119512。',
    '因为商品特殊原因，无法保证完美品相，品相癖勿扰。',
    '下单即付款，超过 10 分钟不付款的会被取消订单。',
    '请勿私自修改信息！需要修改请联系团长，祝大家购物愉快！',
  ];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = AppColors.page(context);

    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: Column(
          children: [
            _header(context, dark),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                children: [
                  _hero(context),
                  const SizedBox(height: 16),
                  _chips(context, dark),
                  const SizedBox(height: 18),
                  _rulesCard(context, dark),
                  const SizedBox(height: 16),
                  _contactCard(context, dark),
                  const SizedBox(height: 18),
                  Text(
                    '代购由团长 TaylorX 独立经营，非 Hi, Swifties 官方业务。下单前请自行确认商品与售后，本平台仅作展示。',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.7,
                      color: dark ? AppColors.darkTextHint : AppColors.textHint,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool dark) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
            color: dark ? AppColors.darkTextPrimary : AppColors.textPrimary,
          ),
          const Expanded(
            child: Text(
              '官方代购',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(width: 44),
        ],
      ),
    );
  }

  Widget _hero(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Stack(
        children: [
          Image.asset('assets/daigou/hero.jpg', fit: BoxFit.cover),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.52),
                  ],
                  stops: const [0.42, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            left: 18,
            right: 18,
            bottom: 16,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'TaylorX 的代购小店',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '黑胶 · 专辑 · 周边　正版拼团直邮',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.86),
                    fontSize: 13,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chips(BuildContext context, bool dark) {
    const items = [
      ('官方正版', Icons.verified_outlined),
      ('拼团直邮', Icons.local_shipping_outlined),
      ('全包价', Icons.price_check_outlined),
    ];
    return Row(
      children: [
        for (final it in items)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: dark ? AppColors.darkPrimaryLight : AppColors.primaryLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(it.$2, size: 14, color: AppColors.primary),
                  const SizedBox(width: 5),
                  Text(
                    it.$1,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _rulesCard(BuildContext context, bool dark) {
    return _card(
      context,
      dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 4,
                height: 16,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '购买须知',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: dark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _rules.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == _rules.length - 1 ? 0 : 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 20,
                    height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _rules[i],
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.65,
                        color: dark ? AppColors.darkTextSecondary : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _contactCard(BuildContext context, bool dark) {
    return _card(
      context,
      dark,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '添加团长 · 进拼团群',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: dark ? AppColors.darkTextPrimary : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '微信号',
                      style: TextStyle(
                        fontSize: 12,
                        color: dark ? AppColors.darkTextHint : AppColors.textHint,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      wechat,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: dark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () async {
                  await Clipboard.setData(const ClipboardData(text: wechat));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('微信号已复制，去微信添加团长'), duration: Duration(seconds: 2)),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('复制'),
                style: TextButton.styleFrom(foregroundColor: AppColors.primary),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Divider(color: dark ? Colors.white12 : AppColors.divider),
          const SizedBox(height: 12),
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.asset('assets/daigou/qr.png', width: 128, height: 128),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '扫码进店',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: dark ? AppColors.darkTextPrimary : AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '微信扫一扫或长按识别小程序码，查看当期拼团商品与开团时间。',
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.6,
                        color: dark ? AppColors.darkTextHint : AppColors.textHint,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, bool dark, {required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: dark ? Colors.black26 : AppColors.cardShadow,
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}
