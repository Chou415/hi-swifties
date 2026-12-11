// 支付宝 SDK 封装：APP 下单、查询、退款、退款查询、关单、通知验签
//
// 依据：
// - alipay.trade.app.pay 属于客户端 SDK 调用类接口，服务端用 sdkExec 生成 orderStr；
// - 查询/退款/退款查询/关单用 exec；
// - 通知验签用 checkNotifySignV2，落地前已核对 alipay-sdk 4.14 类型定义。
'use strict';

const { AlipaySdk } = require('alipay-sdk');
const { loadPaymentConfig } = require('./config');

let sdkInstance = null;
let sdkAppId = '';

// 密钥工具导出的私钥可能是 PKCS#8（BEGIN PRIVATE KEY）或 PKCS#1（BEGIN RSA PRIVATE KEY / 裸 base64），
// alipay-sdk 默认按 PKCS#1 包装，这里按内容自动选择 keyType，避免签名失败。
function resolveKeyType(privateKey) {
  const head = String(privateKey || '').slice(0, 80);
  return head.includes('BEGIN PRIVATE KEY') ? 'PKCS8' : 'PKCS1';
}

function getSdk() {
  const config = loadPaymentConfig();
  if (sdkInstance && sdkAppId === config.appId) return sdkInstance;
  sdkInstance = new AlipaySdk({
    appId: config.appId,
    privateKey: config.privateKey,
    keyType: resolveKeyType(config.privateKey),
    alipayPublicKey: config.alipayPublicKey,
    gateway: config.gateway,
    signType: 'RSA2',
  });
  sdkAppId = config.appId;
  return sdkInstance;
}

// 通知地址可选：未配置公网 HTTPS 地址时省略该字段，由服务端主动查单兜底
function notifyUrl() {
  const value = (process.env.ALIPAY_NOTIFY_URL || '').trim();
  return value || '';
}

// 生成 APP 客户端调起支付宝所需的 orderStr
function createAppPayOrder({ outTradeNo, totalAmount, subject }) {
  const sdk = getSdk();
  const params = {
    bizContent: {
      out_trade_no: outTradeNo,
      total_amount: totalAmount,
      subject,
      product_code: 'QUICK_MSECURITY_PAY',
      timeout_express: '30m',
    },
  };
  const url = notifyUrl();
  if (url) params.notifyUrl = url;
  return sdk.sdkExec('alipay.trade.app.pay', params);
}

async function queryTrade(outTradeNo) {
  const sdk = getSdk();
  return sdk.exec('alipay.trade.query', {
    bizContent: { out_trade_no: outTradeNo },
  });
}

async function refundTrade({ outTradeNo, refundAmount, outRequestNo, reason }) {
  const sdk = getSdk();
  return sdk.exec('alipay.trade.refund', {
    bizContent: {
      out_trade_no: outTradeNo,
      refund_amount: refundAmount,
      out_request_no: outRequestNo,
      refund_reason: reason || '用户申请退款',
    },
  });
}

async function queryRefund({ outTradeNo, outRequestNo }) {
  const sdk = getSdk();
  return sdk.exec('alipay.trade.fastpay.refund.query', {
    bizContent: {
      out_trade_no: outTradeNo,
      out_request_no: outRequestNo,
    },
  });
}

async function closeTrade(outTradeNo) {
  const sdk = getSdk();
  return sdk.exec('alipay.trade.close', {
    bizContent: { out_trade_no: outTradeNo },
  });
}

function verifyNotify(params) {
  const sdk = getSdk();
  if (typeof sdk.checkNotifySignV2 !== 'function') {
    throw new Error('当前 alipay-sdk 未提供 checkNotifySignV2，无法验签');
  }
  return sdk.checkNotifySignV2(params);
}

// 支付宝交易状态 -> 本地业务状态
function mapTradeStatus(tradeStatus) {
  switch (tradeStatus) {
    case 'TRADE_SUCCESS':
    case 'TRADE_FINISHED':
      return 'PAID';
    case 'WAIT_BUYER_PAY':
      return 'PENDING';
    case 'TRADE_CLOSED':
      return 'CLOSED';
    default:
      return 'UNKNOWN';
  }
}

module.exports = {
  createAppPayOrder,
  queryTrade,
  refundTrade,
  queryRefund,
  closeTrade,
  verifyNotify,
  mapTradeStatus,
  notifyUrl,
};
