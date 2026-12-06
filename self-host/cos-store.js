// 腾讯云 COS 存储适配器：给「视频/图片太多、本机磁盘和带宽扛不住」时用。
// 与 local-store.js 保持同样的接口：get(key) / set(key, value) / delete(key)，
// 所以业务代码一行都不用改，只切环境变量 STORAGE=cos。
//
// 需要这些环境变量：
//   STORAGE=cos
//   COS_SECRET_ID / COS_SECRET_KEY   —— 腾讯云 API 密钥（建议用子账号，只给这个桶的读写权限）
//   COS_BUCKET   —— 形如 swifties-1250000000
//   COS_REGION   —— 形如 ap-shanghai
//   COS_PREFIX   —— 可选，对象名前缀，默认 "hi-swifties/"
//
// 内容仍是 base64 文本（和本地盘存的字节一致），所以同一个 key 在两种存储之间能互相对上，
// 迁移时把 data/blobs 下的文件按 key 原样 PUT 上去即可。

import crypto from "node:crypto";

const BUCKET = process.env.COS_BUCKET || "";
const REGION = process.env.COS_REGION || "";
const PREFIX = process.env.COS_PREFIX || "hi-swifties/";
const SECRET_ID = process.env.COS_SECRET_ID || "";
const SECRET_KEY = process.env.COS_SECRET_KEY || "";

const CACHE_TTL = 20_000; // COS 每次读都要走网络，db.json 这种热 key 必须缓存
const cache = new Map(); // key -> { value, at }

let sdkClient = null;

async function client() {
  if (sdkClient) return sdkClient;
  if (!BUCKET || !REGION || !SECRET_ID || !SECRET_KEY) {
    throw new Error("COS 未配置：需要 COS_BUCKET / COS_REGION / COS_SECRET_ID / COS_SECRET_KEY");
  }
  const mod = await import("cos-nodejs-sdk-v5");
  const COS = mod.default || mod;
  sdkClient = new COS({ SecretId: SECRET_ID, SecretKey: SECRET_KEY });
  return sdkClient;
}

function objectKey(key) {
  return PREFIX + String(key);
}

function call(method, params) {
  return new Promise((resolve, reject) => {
    params.Bucket = BUCKET;
    params.Region = REGION;
    method(params, (err, data) => (err ? reject(err) : resolve(data)));
  });
}

export async function get(key) {
  const now = Date.now();
  const hit = cache.get(key);
  if (hit && now - hit.at < CACHE_TTL) return hit.value;

  try {
    const cos = await client();
    const data = await call(cos.getObject.bind(cos), { Key: objectKey(key) });
    const body = data.Body;
    const text = Buffer.isBuffer(body) ? body.toString("utf8") : String(body || "");
    cache.set(key, { value: text, at: now });
    return text;
  } catch (e) {
    // 对象不存在时 COS 返回 404 / NoSuchKey，和本地盘「文件不存在」等价
    const code = e && (e.statusCode === 404 || e.code === "NoSuchKey" || /NoSuchKey/i.test(String(e.code || "")));
    if (code) {
      cache.set(key, { value: null, at: now });
      return null;
    }
    throw e;
  }
}

export async function set(key, value) {
  const text = typeof value === "string" ? value : Buffer.from(value).toString("utf8");
  cache.set(key, { value: text, at: Date.now() });

  const cos = await client();
  await call(cos.putObject.bind(cos), {
    Key: objectKey(key),
    Body: text,
    ContentType: "text/plain; charset=utf-8",
  });
  return true;
}

export async function deleteObject(key) {
  cache.delete(key);
  const cos = await client();
  await call(cos.deleteObject.bind(cos), { Key: objectKey(key) });
  return true;
}

export function storageInfo() {
  return { type: "cos", bucket: BUCKET, region: REGION, prefix: PREFIX };
}

// —— 给客户端直传用的预签名（暂时用不到，先留着）——
// 视频大时可以让浏览器/手机直接 PUT 到 COS，服务器只发签名，省掉中转流量。
export async function presignPut(key, expires = 900) {
  const cos = await client();
  const url = cos.getObjectUrl({
    Bucket: BUCKET,
    Region: REGION,
    Key: objectKey(key),
    Method: "PUT",
    Sign: true,
    Expires: expires,
  });
  return url;
}

export { crypto };
