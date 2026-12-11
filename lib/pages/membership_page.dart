import 'package:flutter/material.dart';

import '../data/payment_api.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'payment_confirm_page.dart';

/// 会员中心（商品页）：会员权益 + 在售套餐
///
/// 目录优先取服务端 `/api/pay/catalog`，不可达时用本地兜底目录，
/// 保证没有后端也能正常浏览页面；金额一律以服务端返回为准。
class MembershipPage extends StatefulWidget {
  const MembershipPage({super.key});

  @override
  State<MembershipPage> createState() => _MembershipPageState();
}

class _MembershipPageState extends State<MembershipPage> {
  List<PaySku> _skus = PaymentApi.fallbackSkus;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final skus = await PaymentApi.fetchCatalog();
    if (!mounted) return;
    setState(() {
      _skus = skus;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('会员中心')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.paddingPage),
        children: [
          _BenefitsCard(),
          const SizedBox(height: AppSpacing.gapCard),
          Row(
            children: [
              Text('选择套餐', style: AppTextStyles.titleCardStyle(context)),
              const Spacer(),
              if (_loading)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Text('共 ${_skus.length} 个', style: AppTextStyles.captionStyle(context)),
            ],
          ),
          const SizedBox(height: AppSpacing.gapSmall),
          for (final item in _skus) ...[
            _SkuCard(
              item: item,
              recommended: item.sku == 'member_year',
              onTap: () => _openConfirm(item),
            ),
            const SizedBox(height: AppSpacing.gapCard),
          ],
          const SizedBox(height: 4),
          _PayNote(),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  void _openConfirm(PaySku item) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PaymentConfirmPage(item: item)),
    );
  }
}

/// 顶部会员权益卡
class _BenefitsCard extends StatelessWidget {
  static const _benefits = ['专属主题', '优先投稿', '会员标识', '积分加速'];

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.primary, Color(0xFFF4A6C6)],
        ),
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        boxShadow: AppSpacing.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.workspace_premium, color: Colors.white, size: 22),
              const SizedBox(width: 8),
              const Text(
                'Hi, Swifties 会员',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            '支持我们维护博物馆与服务器，同时解锁更好用的 Swifties',
            style: TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final b in _benefits)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    b,
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 单个套餐卡片
class _SkuCard extends StatelessWidget {
  final PaySku item;
  final bool recommended;
  final VoidCallback onTap;

  const _SkuCard({
    required this.item,
    required this.recommended,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cardColor = Theme.of(context).cardTheme.color;
    return Material(
      color: cardColor,
      borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.paddingCard),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            item.title,
                            style: AppTextStyles.bodyStyle(context).copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        if (recommended) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.primaryLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              '最划算',
                              style: TextStyle(
                                color: AppColors.primary,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(item.subtitle, style: AppTextStyles.captionStyle(context)),
                    const SizedBox(height: 8),
                    Text(
                      item.priceLabel,
                      style: const TextStyle(
                        color: AppColors.primary,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        height: 1,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusButton),
                  ),
                ),
                child: const Text('立即开通'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 底部说明：支付方式与服务范围
class _PayNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.paddingCard),
      decoration: BoxDecoration(
        color: Theme.of(context).cardTheme.color,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.shield_outlined, size: 16, color: AppColors.textHint),
              const SizedBox(width: 6),
              Text('支付说明', style: AppTextStyles.captionStyle(context)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '支持支付宝 App 支付，支付成功后权益自动发放到当前账号；'
            '虚拟商品一经发放不支持退款，购买前请确认账号信息。',
            style: AppTextStyles.captionStyle(context).copyWith(height: 1.6),
          ),
        ],
      ),
    );
  }
}
