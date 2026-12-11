// 支付宝支付模块定向自检（node --test）
// 覆盖：配置加载边界、商品定价、orderStr 生成与签名、状态映射、金额归一化
import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const config = require('./config.js');
const client = require('./alipay-client.js');
const catalog = require('./catalog.js');

test('沙箱配置从项目根加载，私钥使用 PKCS#1 字段', () => {
  const cfg = config.loadPaymentConfig();
  assert.equal(cfg.mode, 'sandbox');
  assert.ok(cfg.appId.length > 0);
  assert.ok(cfg.privateKey.length > 0);
  assert.ok(cfg.alipayPublicKey.length > 0);
  assert.ok(cfg.sellerId || cfg.sellerEmail);
  assert.equal(cfg.gateway, 'https://openapi-sandbox.dl.alipaydev.com/gateway.do');
});

test('商品定价由服务端决定，未知 sku 不通过', () => {
  const item = catalog.resolveSku('member_month');
  assert.equal(item.amount, '12.00');
  assert.equal(item.grant, 'member:30d');
  assert.equal(catalog.resolveSku('not_exist'), null);
});

test('orderStr 带 method、sign、RSA2 与 APP 支付业务字段', () => {
  const orderStr = client.createAppPayOrder({
    outTradeNo: 'HS20260101000000TEST',
    totalAmount: '12.00',
    subject: 'Hi, Swifties 会员·月卡',
  });
  const decoded = decodeURIComponent(orderStr);
  assert.ok(decoded.includes('method=alipay.trade.app.pay'));
  assert.ok(decoded.includes('sign_type=RSA2'));
  assert.ok(/sign=/.test(decoded));
  assert.ok(decoded.includes('QUICK_MSECURITY_PAY'));
  assert.ok(!decoded.includes('notify_url'), '未配置公网通知地址时不得传空值');
});

test('交易状态映射只把 SUCCESS/FINISHED 视为已支付', () => {
  assert.equal(client.mapTradeStatus('TRADE_SUCCESS'), 'PAID');
  assert.equal(client.mapTradeStatus('TRADE_FINISHED'), 'PAID');
  assert.equal(client.mapTradeStatus('WAIT_BUYER_PAY'), 'PENDING');
  assert.equal(client.mapTradeStatus('TRADE_CLOSED'), 'CLOSED');
  assert.equal(client.mapTradeStatus('WHATEVER'), 'UNKNOWN');
});

test('假签名通知验签必须抛出异常或返回 false', () => {
  const params = {
    app_id: config.loadPaymentConfig().appId,
    out_trade_no: 'HS20260101000000TEST',
    trade_status: 'TRADE_SUCCESS',
    total_amount: '12.00',
    sign: 'FAKE',
    sign_type: 'RSA2',
  };
  let verdict = false;
  try {
    verdict = client.verifyNotify(params);
  } catch (error) {
    verdict = false;
  }
  assert.equal(verdict, false);
});
