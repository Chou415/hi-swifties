// 支付宝支付配置加载（AI 移动应用收款）
//
// 规则：
// - 只从项目根 .alipay-sandbox.json 读取沙箱配置，或从环境变量读取生产配置；
// - 不从源码、前端、旧 .env 或示例值回退；
// - Node.js 使用 PKCS#1 私钥字段 appPrivatePkcsKey，原样使用，不做格式转换。
'use strict';

const fs = require('fs');
const path = require('path');

const PROJECT_ROOT = path.resolve(__dirname, '..', '..');
// 沙箱配置位置：优先环境变量，其次当前工作目录（线上 systemd WorkingDirectory），最后模块相对路径
const SANDBOX_FILE = process.env.ALIPAY_SANDBOX_FILE
  || (fs.existsSync(path.join(process.cwd(), '.alipay-sandbox.json'))
    ? path.join(process.cwd(), '.alipay-sandbox.json')
    : path.join(PROJECT_ROOT, '.alipay-sandbox.json'));
const SANDBOX_GATEWAY = 'https://openapi-sandbox.dl.alipaydev.com/gateway.do';
const PROD_GATEWAY = 'https://openapi.alipay.com/gateway.do';

// 生产应用私钥：支持直接注入字符串，或通过 ALIPAY_APP_PRIVATE_KEY_FILE 指向服务器上的密钥文件
function readProductionPrivateKey() {
  const inline = (process.env.ALIPAY_APP_PRIVATE_KEY || '').trim();
  if (inline) return inline;
  const file = (process.env.ALIPAY_APP_PRIVATE_KEY_FILE || '').trim();
  if (file && fs.existsSync(file)) return fs.readFileSync(file, 'utf8').trim();
  return '';
}

function requireText(value, name) {
  const text = typeof value === 'string' ? value.trim() : '';
  if (!text) throw new Error(`支付宝配置缺少字段：${name}`);
  return text;
}

function readSandboxFile() {
  if (!fs.existsSync(SANDBOX_FILE)) {
    throw new Error(`未找到沙箱配置：${SANDBOX_FILE}`);
  }
  return JSON.parse(fs.readFileSync(SANDBOX_FILE, 'utf8'));
}

// 沙箱：appIds[0] + sandboxAccounts.partner
function loadSandboxConfig() {
  const data = readSandboxFile();
  const app = Array.isArray(data.appIds) ? data.appIds[0] : null;
  if (!app) throw new Error('沙箱配置缺少 appIds[0]');
  const partner = data.sandboxAccounts && data.sandboxAccounts.partner;
  if (!partner) throw new Error('沙箱配置缺少 sandboxAccounts.partner');

  return {
    mode: 'sandbox',
    appId: requireText(app.appId, 'appIds[0].appId'),
    privateKey: requireText(app.appPrivatePkcsKey, 'appIds[0].appPrivatePkcsKey'),
    alipayPublicKey: requireText(app.alipayPublicKey, 'appIds[0].alipayPublicKey'),
    gateway: SANDBOX_GATEWAY,
    sellerId: requireText(partner.userId, 'sandboxAccounts.partner.userId'),
    sellerEmail: partner.email ? String(partner.email).trim() : '',
  };
}

// 生产：环境变量注入，四要素必须同属一套应用
function loadProductionConfig() {
  const gateway = (process.env.ALIPAY_GATEWAY || PROD_GATEWAY).trim();
  return {
    mode: 'production',
    appId: requireText(process.env.ALIPAY_APP_ID, 'ALIPAY_APP_ID'),
    privateKey: requireText(readProductionPrivateKey(), 'ALIPAY_APP_PRIVATE_KEY(_FILE)'),
    alipayPublicKey: requireText(process.env.ALIPAY_ALIPAY_PUBLIC_KEY, 'ALIPAY_ALIPAY_PUBLIC_KEY'),
    gateway: gateway || PROD_GATEWAY,
    sellerId: (process.env.ALIPAY_SELLER_ID || '').trim(),
    sellerEmail: (process.env.ALIPAY_SELLER_EMAIL || '').trim(),
  };
}

function hasProductionEnv() {
  return Boolean(
    (process.env.ALIPAY_APP_ID || '').trim()
      && readProductionPrivateKey()
      && (process.env.ALIPAY_ALIPAY_PUBLIC_KEY || '').trim(),
  );
}

let cached = null;

function loadPaymentConfig() {
  if (cached) return cached;
  const config = hasProductionEnv() ? loadProductionConfig() : loadSandboxConfig();
  if (!config.sellerId && !config.sellerEmail) {
    throw new Error('支付宝配置缺少 seller_id / seller_email，无法校验通知归属');
  }
  cached = Object.freeze(config);
  return cached;
}

function describeMode() {
  try {
    const config = loadPaymentConfig();
    return { mode: config.mode, gateway: config.gateway, appId: config.appId };
  } catch (error) {
    return { mode: 'unavailable', error: error.message };
  }
}

module.exports = {
  PROJECT_ROOT,
  SANDBOX_FILE,
  loadPaymentConfig,
  describeMode,
  hasProductionEnv,
};
