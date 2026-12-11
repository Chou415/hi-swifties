// 付费商品目录（服务端定价，客户端只传 sku，金额一律以本表为准）
'use strict';

const CATALOG = {
  member_month: { amount: '12.00', subject: 'Hi, Swifties 会员·月卡', grant: 'member:30d' },
  member_year: { amount: '88.00', subject: 'Hi, Swifties 会员·年卡', grant: 'member:365d' },
  points_600: { amount: '6.00', subject: 'Swifties 积分包 600 分', grant: 'points:600' },
  theme_pink: { amount: '18.00', subject: '主页装扮·樱花粉主题', grant: 'theme:pink' },
  group_ticket: { amount: '9.90', subject: 'TaylorX 拼团券', grant: 'groupbuy:ticket' },
  // 仅用于上线初期 0.01 元真实交易验证（aipay 线上验证节点），验证完成后从目录移除
  verify_001: { amount: '0.01', subject: 'Hi, Swifties 支付链路验证（0.01元）', grant: 'verify:001' },
};

const ALIASES = {
  membership_month: 'member_month',
  membership_year: 'member_year',
  member_monthly: 'member_month',
  member_yearly: 'member_year',
  points_pack_600: 'points_600',
};

function resolveSku(rawSku) {
  const sku = String(rawSku || '').trim();
  const key = ALIASES[sku] || sku;
  return CATALOG[key] ? { sku: key, ...CATALOG[key] } : null;
}

function listSkus() {
  return Object.keys(CATALOG).map((sku) => ({ sku, ...CATALOG[sku] }));
}

module.exports = { resolveSku, listSkus, CATALOG };
