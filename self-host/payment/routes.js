// 支付宝支付 HTTP 路由（零依赖，挂在 server/index.js 的 http.createServer 里）
//
// 覆盖：下单、查单、异步通知、退款、退款查询、关单、未决订单补偿轮询。
// 订单与通知事件落 db.json，幂等键为 out_trade_no / notify_id。
'use strict';

const crypto = require('crypto');
const alipay = require('./alipay-client');
const catalog = require('./catalog');
const { loadPaymentConfig, describeMode } = require('./config');

const PENDING_SWEEP_WINDOW_MS = 24 * 60 * 60 * 1000;

// —— 工具 ——

function sendJson(res, status, payload) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, X-Admin-Token',
    'Cache-Control': 'no-store',
  });
  res.end(JSON.stringify(payload));
}

function readRawBody(req, limit = 1024 * 1024) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (chunk) => {
      size += chunk.length;
      if (size > limit) {
        reject(new Error('请求体过大'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function formParams(raw) {
  const params = {};
  for (const [key, value] of new URLSearchParams(raw)) params[key] = value;
  return params;
}

function jsonBody(raw) {
  if (!raw) return {};
  return JSON.parse(raw);
}

// “元”为单位两位小数字符串，避免浮点比较
function normalizeAmount(value) {
  if (value == null) return null;
  const text = String(value).trim();
  const match = text.match(/^(\d+)(?:\.(\d{1,2}))?$/);
  if (!match) return null;
  return `${BigInt(match[1]).toString()}.${(match[2] || '').padEnd(2, '0')}`;
}

function newOutTradeNo() {
  const stamp = new Date().toISOString().replace(/\D/g, '').slice(0, 14);
  const rand = crypto.randomBytes(4).toString('hex').toUpperCase();
  return `HS${stamp}${rand}`;
}

function adminAllowed(req) {
  const expected = (process.env.ALIPAY_ADMIN_TOKEN || '').trim();
  if (!expected) return false;
  const given = String(req.headers['x-admin-token'] || '').trim();
  if (!given || given.length !== expected.length) return false;
  return crypto.timingSafeEqual(Buffer.from(given), Buffer.from(expected));
}

function findOrder(db, outTradeNo) {
  return (db.paymentOrders || []).find((order) => order.outTradeNo === outTradeNo) || null;
}

function findRefund(db, outTradeNo, outRequestNo) {
  return (db.paymentRefunds || []).find(
    (item) => item.outTradeNo === outTradeNo && item.outRequestNo === outRequestNo,
  ) || null;
}

// 幂等：同一订单只落一次权益
function grantOnce(db, saveDb, order) {
  db.paymentGrants = db.paymentGrants || [];
  if (db.paymentGrants.some((grant) => grant.orderId === order.outTradeNo)) return false;
  db.paymentGrants.push({
    orderId: order.outTradeNo,
    userId: order.userId,
    sku: order.sku,
    grant: order.grant,
    createdAt: new Date().toISOString(),
  });
  saveDb();
  return true;
}

// 幂等标记已支付
function settlePaid(db, saveDb, order, detail = {}) {
  if (order.status === 'PAID' || order.status === 'REFUNDED') {
    if (!grantOnce(db, saveDb, order)) saveDb();
    return false;
  }
  if (order.status === 'CLOSED') return false;
  order.status = 'PAID';
  order.paidAt = new Date().toISOString();
  if (detail.tradeNo) order.tradeNo = detail.tradeNo;
  if (detail.appId) order.appId = detail.appId;
  order.lastQueryAt = new Date().toISOString();
  saveDb();
  grantOnce(db, saveDb, order);
  return true;
}

function paidStatusOk(tradeStatus) {
  return tradeStatus === 'TRADE_SUCCESS' || tradeStatus === 'TRADE_FINISHED';
}

function sellerMatches(config, params) {
  const sellerId = params.seller_id || '';
  const sellerEmail = params.seller_email || '';
  return Boolean(
    (config.sellerId && sellerId === config.sellerId)
      || (config.sellerEmail && sellerEmail === config.sellerEmail),
  );
}

// —— 接口实现 ——

async function handleCreate(ctx, req, res) {
  const user = ctx.currentUser(req);
  if (!user) return sendJson(res, 401, { message: '请先登录' });

  let body;
  try {
    body = jsonBody(await readRawBody(req));
  } catch (error) {
    return sendJson(res, 400, { message: '请求格式不正确' });
  }

  const item = catalog.resolveSku(body.sku);
  if (!item) return sendJson(res, 400, { message: '商品不存在' });

  return createOrder(ctx.db, ctx.saveDb, user, item, res);
}

function createOrder(db, saveDb, user, item, res) {
  const order = {
    outTradeNo: newOutTradeNo(),
    userId: user.id,
    sku: item.sku,
    subject: item.subject,
    totalAmount: item.amount,
    grant: item.grant,
    status: 'PENDING',
    createdAt: new Date().toISOString(),
  };

  let orderStr;
  try {
    orderStr = alipay.createAppPayOrder({
      outTradeNo: order.outTradeNo,
      totalAmount: order.totalAmount,
      subject: order.subject,
    });
  } catch (error) {
    console.error('[pay] 下单失败：', error.message);
    return sendJson(res, 500, { message: '发起支付失败，请稍后再试' });
  }

  db.paymentOrders = db.paymentOrders || [];
  db.paymentOrders.push(order);
  saveDb();

  return sendJson(res, 200, {
    outTradeNo: order.outTradeNo,
    orderStr,
    subject: order.subject,
    totalAmount: order.totalAmount,
    mode: loadPaymentConfig().mode,
  });
}

async function handleStatus(ctx, req, res, url) {
  const user = ctx.currentUser(req);
  if (!user) return sendJson(res, 401, { message: '请先登录' });

  const outTradeNo = String(url.searchParams.get('outTradeNo') || '').trim();
  if (!outTradeNo) return sendJson(res, 400, { message: '缺少订单号' });

  const order = findOrder(ctx.db, outTradeNo);
  if (!order) return sendJson(res, 404, { message: '订单不存在' });
  if (order.userId !== user.id) return sendJson(res, 403, { message: '无权查看该订单' });

  if (order.status === 'PENDING') {
    await reconcileOrder(ctx.db, ctx.saveDb, order, { reason: 'client-status-poll' });
  }

  return sendJson(res, 200, {
    outTradeNo: order.outTradeNo,
    status: order.status,
    sku: order.sku,
    totalAmount: order.totalAmount,
    paidAt: order.paidAt || null,
  });
}

// 与支付宝对账：查询结果为准，幂等落库
async function reconcileOrder(db, saveDb, order, options = {}) {
  if (!order) return { status: 'MISSING' };
  if (order.status === 'PAID' || order.status === 'REFUNDED' || order.status === 'CLOSED') {
    return { status: order.status };
  }
  try {
    const result = await alipay.queryTrade(order.outTradeNo);
    order.lastQueryAt = new Date().toISOString();
    if (result.code !== '10000') {
      order.lastQueryCode = result.code || 'UNKNOWN';
      saveDb();
      return { status: order.status, code: result.code || null, reason: options.reason || '' };
    }
    const mapped = alipay.mapTradeStatus(result.trade_status);
    const amountOk = normalizeAmount(result.total_amount) === normalizeAmount(order.totalAmount);
    if (mapped === 'PAID' && amountOk) {
      settlePaid(db, saveDb, order, { tradeNo: result.trade_no, appId: result.app_id });
      return { status: order.status, tradeStatus: result.trade_status };
    }
    if (mapped === 'CLOSED') {
      order.status = 'CLOSED';
      order.closedAt = new Date().toISOString();
      saveDb();
    } else if (mapped === 'PAID' && !amountOk) {
      console.warn('[pay] 金额不一致，保持待确认：', order.outTradeNo);
      order.amountMismatch = true;
      saveDb();
    }
    return { status: order.status, tradeStatus: result.trade_status };
  } catch (error) {
    order.lastQueryError = String(error.message || error).slice(0, 120);
    saveDb();
    return { status: order.status, error: 'query-failed' };
  }
}

async function handleNotify(ctx, req, res) {
  let params = {};
  try {
    params = formParams(await readRawBody(req));
  } catch (error) {
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    return res.end('fail');
  }

  const replyFail = (reason) => {
    console.warn('[pay] 通知拒收：', reason, params.out_trade_no || '');
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    return res.end('fail');
  };

  try {
    const config = loadPaymentConfig();

    if (params.app_id !== config.appId) return replyFail('app_id 不匹配');
    if (!alipay.verifyNotify(params)) return replyFail('验签失败');

    const order = findOrder(ctx.db, params.out_trade_no);
    if (!order) return replyFail('订单不存在');
    if (normalizeAmount(params.total_amount) !== normalizeAmount(order.totalAmount)) {
      return replyFail('金额不一致');
    }
    if (!sellerMatches(config, params)) return replyFail('收款方不匹配');

    // 事件级幂等：同一 notify_id / 同一交易状态不重复处理
    ctx.db.paymentNotifyEvents = ctx.db.paymentNotifyEvents || [];
    const eventKey = params.notify_id || `${params.notify_type || 'trade'}:${params.trade_no}:${params.trade_status}`;
    const duplicated = ctx.db.paymentNotifyEvents.some((event) => event.eventKey === eventKey);
    if (!duplicated) {
      ctx.db.paymentNotifyEvents.push({
        eventKey,
        notifyId: params.notify_id || '',
        tradeNo: params.trade_no || '',
        outTradeNo: params.out_trade_no || '',
        tradeStatus: params.trade_status || '',
        receivedAt: new Date().toISOString(),
      });
      ctx.saveDb();
    }

    const isPaidEvent = paidStatusOk(params.trade_status)
      && !params.out_biz_no
      && !params.gmt_refund
      && !params.refund_fee;

    if (isPaidEvent) {
      settlePaid(ctx.db, ctx.saveDb, order, { tradeNo: params.trade_no, appId: params.app_id });
    } else if (params.trade_status === 'TRADE_CLOSED' && order.status === 'PENDING') {
      order.status = 'CLOSED';
      order.closedAt = new Date().toISOString();
      ctx.saveDb();
    }

    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    return res.end('success');
  } catch (error) {
    console.error('[pay] 通知处理异常：', error.message);
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    return res.end('fail');
  }
}

async function handleRefund(ctx, req, res) {
  if (!adminAllowed(req)) return sendJson(res, 403, { message: '无操作权限' });

  let body;
  try {
    body = jsonBody(await readRawBody(req));
  } catch (error) {
    return sendJson(res, 400, { message: '请求格式不正确' });
  }

  const outTradeNo = String(body.outTradeNo || '').trim();
  const order = findOrder(ctx.db, outTradeNo);
  if (!order) return sendJson(res, 404, { message: '订单不存在' });
  if (order.status !== 'PAID') return sendJson(res, 409, { message: '订单未支付，不能退款' });

  const refundAmount = normalizeAmount(body.amount || order.totalAmount);
  if (!refundAmount) return sendJson(res, 400, { message: '退款金额不合法' });
  if (BigInt(refundAmount.replace('.', '')) > BigInt(String(order.totalAmount).replace('.', ''))) {
    return sendJson(res, 400, { message: '退款金额不能超过订单金额' });
  }

  // 同一退款失败重试必须复用原 out_request_no
  const outRequestNo = String(body.outRequestNo || '').trim() || `RF${order.outTradeNo}`;
  const existing = findRefund(ctx.db, outTradeNo, outRequestNo);
  if (existing && existing.status === 'SUCCESS') {
    return sendJson(res, 200, { outRequestNo, status: 'SUCCESS', replay: true });
  }

  let result;
  try {
    result = await alipay.refundTrade({
      outTradeNo,
      refundAmount,
      outRequestNo,
      reason: body.reason,
    });
  } catch (error) {
    return sendJson(res, 502, { message: '退款请求失败，请稍后用同一退款单号重试' });
  }

  ctx.db.paymentRefunds = ctx.db.paymentRefunds || [];
  const record = existing || {
    outTradeNo,
    outRequestNo,
    amount: refundAmount,
    requestedAt: new Date().toISOString(),
    status: 'REQUESTED',
  };
  if (!existing) ctx.db.paymentRefunds.push(record);

  if (result.code === '10000' && result.fund_change === 'Y') {
    record.status = 'SUCCESS';
    record.refundFee = result.refund_fee || refundAmount;
    record.finishedAt = new Date().toISOString();
    order.status = 'REFUNDED';
    order.refundedAt = record.finishedAt;
  } else {
    record.status = 'UNKNOWN';
    record.lastResult = result.code ? `${result.code}` : 'NO_CODE';
  }
  ctx.saveDb();

  return sendJson(res, 200, {
    outRequestNo,
    status: record.status,
    refundFee: record.refundFee || null,
    code: result.code || null,
  });
}

async function handleRefundQuery(ctx, req, res) {
  if (!adminAllowed(req)) return sendJson(res, 403, { message: '无操作权限' });

  let body;
  try {
    body = jsonBody(await readRawBody(req));
  } catch (error) {
    return sendJson(res, 400, { message: '请求格式不正确' });
  }

  const outTradeNo = String(body.outTradeNo || '').trim();
  const outRequestNo = String(body.outRequestNo || '').trim();
  if (!outTradeNo || !outRequestNo) return sendJson(res, 400, { message: '缺少订单号或退款单号' });

  let result;
  try {
    result = await alipay.queryRefund({ outTradeNo, outRequestNo });
  } catch (error) {
    return sendJson(res, 502, { message: '退款查询失败' });
  }

  const record = findRefund(ctx.db, outTradeNo, outRequestNo);
  const success = result.code === '10000' && result.refund_status === 'REFUND_SUCCESS';
  if (record && success) {
    record.status = 'SUCCESS';
    record.refundFee = result.refund_amount || record.refundFee;
    record.finishedAt = record.finishedAt || new Date().toISOString();
    const order = findOrder(ctx.db, outTradeNo);
    if (order && order.status === 'PAID') {
      order.status = 'REFUNDED';
      order.refundedAt = record.finishedAt;
    }
    ctx.saveDb();
  }

  return sendJson(res, 200, {
    code: result.code || null,
    refundStatus: result.refund_status || null,
    refundAmount: result.refund_amount || null,
    localStatus: record ? record.status : 'UNKNOWN',
  });
}

async function handleClose(ctx, req, res) {
  if (!adminAllowed(req)) return sendJson(res, 403, { message: '无操作权限' });

  let body;
  try {
    body = jsonBody(await readRawBody(req));
  } catch (error) {
    return sendJson(res, 400, { message: '请求格式不正确' });
  }

  const outTradeNo = String(body.outTradeNo || '').trim();
  const order = findOrder(ctx.db, outTradeNo);
  if (!order) return sendJson(res, 404, { message: '订单不存在' });
  if (order.status === 'PAID' || order.status === 'REFUNDED') {
    return sendJson(res, 409, { message: '已支付订单不能关闭，请走退款' });
  }

  let result;
  try {
    result = await alipay.closeTrade(outTradeNo);
  } catch (error) {
    return sendJson(res, 502, { message: '关单请求失败' });
  }

  if (result.code === '10000') {
    order.status = 'CLOSED';
    order.closedAt = new Date().toISOString();
    ctx.saveDb();
  }

  return sendJson(res, 200, { code: result.code || null, status: order.status });
}

function handleCatalog(req, res) {
  return sendJson(res, 200, { items: catalog.listSkus(), payment: describeMode() });
}

// —— 未决订单补偿：启动时与定时执行 ——

async function sweepPending(db, saveDb) {
  const orders = db.paymentOrders || [];
  const now = Date.now();
  for (const order of orders) {
    if (order.status !== 'PENDING') continue;
    const created = Date.parse(order.createdAt || '');
    if (!Number.isFinite(created) || now - created > PENDING_SWEEP_WINDOW_MS) continue;
    await reconcileOrder(db, saveDb, order, { reason: 'background-sweep' });
  }
}

// —— 路由分发 ——

async function handle(ctx, req, res, route, url) {
  if (route === '/api/pay/catalog' && req.method === 'GET') {
    handleCatalog(req, res);
    return true;
  }
  if (route === '/api/pay/alipay/create' && req.method === 'POST') {
    await handleCreate(ctx, req, res);
    return true;
  }
  if (route === '/api/pay/alipay/status' && req.method === 'GET') {
    await handleStatus(ctx, req, res, url);
    return true;
  }
  if (route === '/api/pay/alipay/notify' && req.method === 'POST') {
    await handleNotify(ctx, req, res);
    return true;
  }
  if (route === '/api/pay/alipay/refund' && req.method === 'POST') {
    await handleRefund(ctx, req, res);
    return true;
  }
  if (route === '/api/pay/alipay/refund-query' && req.method === 'POST') {
    await handleRefundQuery(ctx, req, res);
    return true;
  }
  if (route === '/api/pay/alipay/close' && req.method === 'POST') {
    await handleClose(ctx, req, res);
    return true;
  }
  return false;
}

module.exports = { handle, sweepPending, reconcileOrder, handleCreate };
