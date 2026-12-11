// Antideploy / 常驻 Node 服务入口。
// 把 Node 原生请求适配成 Web Request，交给与 Netlify 同一份路由逻辑处理。
// 同进程顺带托管 Flutter Web（PWA）产物：页面与接口同源，Web 端 `Uri.base.origin` 直接指回自己。

import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { Readable } from "node:stream";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";
import { createHandler } from "./core.js";

// 存储方式三选一：
//   STORAGE=local -> 写本机磁盘（自托管，配 DATA_DIR），当前生产用的就是这个
//   STORAGE=cos   -> 写腾讯云 COS（视频多了以后切这个，配 COS_* 环境变量）
//   其它/不填      -> 写 GitHub 私有仓库（Antideploy 这类无持久磁盘的托管）
const STORAGE_MODE = String(process.env.STORAGE || "").toLowerCase();
const store =
  STORAGE_MODE === "local"
    ? await import("./local-store.js")
    : STORAGE_MODE === "cos"
      ? await import("./cos-store.js")
      : await import("./github-store.js");
console.log(`[storage] mode=${STORAGE_MODE || "github"} ${store.storageInfo ? JSON.stringify(store.storageInfo()) : ""}`);

const handler = createHandler(store);

const HERE = path.dirname(fileURLToPath(import.meta.url));
const PUBLIC_DIR = path.join(HERE, "public");

// 这些前缀归后端接口，静态托管让路
const API_PREFIXES = ["/api", "/auth", "/admin", "/uploads/", "/v/", "/health"];

// —— 支付宝 AI 移动应用收款（CJS 支付模块，独立支付库 data/payment-db.json）——
// 支付模块是零依赖 CJS（payment/*.js + alipay-sdk），这里用 createRequire 加载，
// 并把它需要的 ctx（当前用户 / 支付库读写）桥接到本服务的用户体系与磁盘。
let paymentRoutes = null;
let paymentDb = null;
let savePaymentDb = null;
try {
  const require = createRequire(import.meta.url);
  paymentRoutes = require("./payment/routes.js");
  const PAY_DATA_DIR = process.env.DATA_DIR || path.join(HERE, "data");
  const paymentDbPath = path.join(PAY_DATA_DIR, "payment-db.json");
  const PAYMENT_EMPTY = {
    paymentOrders: [],
    paymentRefunds: [],
    paymentGrants: [],
    paymentNotifyEvents: [],
  };
  try {
    paymentDb = JSON.parse(fs.readFileSync(paymentDbPath, "utf8"));
  } catch {
    paymentDb = { ...PAYMENT_EMPTY };
  }
  for (const key of Object.keys(PAYMENT_EMPTY)) {
    if (!Array.isArray(paymentDb[key])) paymentDb[key] = [];
  }
  savePaymentDb = () => {
    const tmp = `${paymentDbPath}.tmp-${process.pid}`;
    fs.writeFileSync(tmp, JSON.stringify(paymentDb, null, 2));
    fs.renameSync(tmp, paymentDbPath);
  };
  // 与 core.js currentUser 同一套 token 规则：Authorization: Bearer <token>，查主库 users
  const paymentCurrentUser = (req) => {
    const auth = String(req.headers.authorization || "");
    const token = auth.replace(/^Bearer\s+/i, "").trim();
    if (!token) return null;
    try {
      const mainDbPath = path.join(PAY_DATA_DIR, "db.json");
      const mainDb = JSON.parse(fs.readFileSync(mainDbPath, "utf8"));
      return (mainDb.users || []).find((u) => u.token && u.token === token) || null;
    } catch {
      return null;
    }
  };
  const paymentCtx = { db: paymentDb, saveDb: savePaymentDb, currentUser: paymentCurrentUser };
  globalThis.__paymentCtx = paymentCtx;
  console.log("[pay] 支付模块已加载，支付库：", paymentDbPath);
} catch (error) {
  console.error("[pay] 支付模块加载失败：", error && error.message);
}

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".apk": "application/vnd.android.package-archive",
  ".mp4": "video/mp4",
  ".m4v": "video/mp4",
  ".mov": "video/quicktime",
  ".js": "application/javascript; charset=utf-8",
  ".mjs": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".webmanifest": "application/manifest+json; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".wasm": "application/wasm",
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".svg": "image/svg+xml",
  ".ico": "image/x-icon",
  ".ttf": "font/ttf",
  ".otf": "font/otf",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
  ".bin": "application/octet-stream",
  ".map": "application/json; charset=utf-8",
  ".txt": "text/plain; charset=utf-8",
};

const GZIP_TYPES = new Set([
  "text/html; charset=utf-8",
  "application/javascript; charset=utf-8",
  "application/json; charset=utf-8",
  "application/manifest+json; charset=utf-8",
  "text/css; charset=utf-8",
  "application/wasm",
  "image/svg+xml",
  "text/plain; charset=utf-8",
  "font/ttf",
  "font/otf",
  "font/woff",
  "font/woff2",
]);

// 压缩结果缓存，避免每次请求都压 7MB 的 canvaskit.wasm
const gzipCache = new Map();
const GZIP_CACHE_MAX = 24;

// 选哪个压缩：iOS Safari 支持 br，体积比 gzip 小 20%~25%
function pickEncoding(ae, type, size) {
  const v = String(ae || "");
  if (!GZIP_TYPES.has(type) || size <= 1024) return "";
  if (/\bbr\b/.test(v)) return "br";
  if (/\bgzip\b/.test(v)) return "gz";
  return "";
}

function isApiPath(pathname) {
  // /admin 与 /admin/ 是审核台页面本体，交给静态目录发 index.html；
  // 具体接口都带更长的路径（/admin/login、/admin/posts …），不受影响。
  if (pathname === "/admin" || pathname === "/admin/") return false;
  return API_PREFIXES.some((p) => pathname === p || pathname.startsWith(p));
}

function contentType(file) {
  return MIME[path.extname(file).toLowerCase()] || "application/octet-stream";
}

function cacheControl(file) {
  const base = path.basename(file);
  const p = file.replace(/\\/g, "/");
  if (
    base === "index.html" ||
    base === "flutter_bootstrap.js" ||
    base === "version.json" ||
    base === "flutter_service_worker.js" ||
    base === "sw.js" ||
    base === "main.dart.js"
  ) {
    return "no-cache, must-revalidate";
  }
  // 引擎与字体：内容不变，直接锁一年，iOS Safari 才不会每次开门就重拉 7MB
  if (p.includes("/canvaskit/") || p.includes("/fonts/") || p.includes("/splash/")) {
    return "public, max-age=31536000, immutable";
  }
  return "public, max-age=86400, must-revalidate";
}

function sendFile(req, res, file, statusCode = 200) {
  const type = contentType(file);
  const stat = fs.statSync(file);
  const etag = `W/"${stat.size.toString(16)}-${Math.floor(stat.mtimeMs).toString(16)}"`;

  const headers = {
    "Content-Type": type,
    "Cache-Control": cacheControl(file),
    ETag: etag,
    "Last-Modified": stat.mtime.toUTCString(),
    "Access-Control-Allow-Origin": "*",
  };

  if (req.headers["if-none-match"] === etag) {
    res.writeHead(304, headers);
    res.end();
    return;
  }

  const enc = pickEncoding(req.headers["accept-encoding"], type, stat.size);
  const isHead = (req.method || "GET") === "HEAD";

  if (!enc) {
    headers["Accept-Ranges"] = "bytes";
    // 支持断点续传：微信/浏览器下大文件断流后能接着下，而不是从头再来
    const range = String(req.headers["range"] || "");
    const m = range.match(/bytes=(\d*)-(\d*)/);
    if (m && (m[1] || m[2])) {
      let start = m[1] ? Number(m[1]) : Math.max(0, stat.size - Number(m[2]));
      let end = m[1] && m[2] ? Number(m[2]) : stat.size - 1;
      if (!Number.isFinite(start) || !Number.isFinite(end)) { start = 0; end = stat.size - 1; }
      if (start > end || start >= stat.size) {
        res.writeHead(416, { ...headers, "Content-Range": `bytes */${stat.size}` });
        res.end();
        return;
      }
      end = Math.min(end, stat.size - 1);
      headers["Content-Range"] = `bytes ${start}-${end}/${stat.size}`;
      headers["Content-Length"] = end - start + 1;
      res.writeHead(206, headers);
      if (isHead) { res.end(); return; }
      fs.createReadStream(file, { start, end }).pipe(res);
      return;
    }
    headers["Content-Length"] = stat.size;
    res.writeHead(statusCode, headers);
    if (isHead) {
      res.end();
      return;
    }
    fs.createReadStream(file).pipe(res);
    return;
  }

  const key = `${enc}:${file}:${stat.size}:${Math.floor(stat.mtimeMs)}`;
  let buf = gzipCache.get(key);
  if (!buf) {
    const raw = fs.readFileSync(file);
    buf =
      enc === "br"
        ? zlib.brotliCompressSync(raw, {
            params: {
              [zlib.constants.BROTLI_PARAM_QUALITY]: 5,
              [zlib.constants.BROTLI_PARAM_SIZE_HINT]: raw.length,
            },
          })
        : zlib.gzipSync(raw, { level: 6 });
    if (gzipCache.size >= GZIP_CACHE_MAX) gzipCache.delete(gzipCache.keys().next().value);
    gzipCache.set(key, buf);
  }
  headers["Content-Encoding"] = enc === "br" ? "br" : "gzip";
  headers["Vary"] = "Accept-Encoding";
  headers["Content-Length"] = buf.length;
  res.writeHead(statusCode, headers);
  if (isHead) {
    res.end();
    return;
  }
  res.end(buf);
}

// 缺字回退字体：CanvasKit 会按 /fonts/gstatic/notosanssc/v40/<hash>.<idx>.woff2 来取。
// 服务端抓一次、落盘永久复用，国内用户不再直连 fonts.gstatic.com。
const FONT_UPSTREAM = "https://fonts.gstatic.com/s/";
const FONT_CACHE_DIR = path.join(PUBLIC_DIR, "fonts", "gstatic");

async function tryServeGstaticFont(req, res, pathname) {
  const prefix = "/fonts/gstatic/";
  if (!pathname.startsWith(prefix)) return false;
  const rel = pathname.slice(prefix.length);
  if (!rel || rel.includes("..") || !/^[a-zA-Z0-9._/-]+$/.test(rel)) {
    res.writeHead(404, { "Content-Type": "text/plain" });
    res.end("bad path");
    return true;
  }
  const file = path.join(FONT_CACHE_DIR, rel);
  if (fs.existsSync(file) && fs.statSync(file).isFile()) {
    sendFile(req, res, file);
    return true;
  }
  try {
    const upstream = await fetch(FONT_UPSTREAM + rel, {
      headers: { "User-Agent": "Mozilla/5.0 (compatible; HiSwifties/1.0)" },
    });
    if (!upstream.ok) {
      res.writeHead(404, { "Content-Type": "text/plain", "Cache-Control": "public, max-age=600" });
      res.end("font not found");
      return true;
    }
    const buf = Buffer.from(await upstream.arrayBuffer());
    fs.mkdirSync(path.dirname(file), { recursive: true });
    fs.writeFileSync(file, buf);
    console.log(`[font] 缓存 ${rel} ${(buf.length / 1024).toFixed(1)}KB`);
    sendFile(req, res, file);
    return true;
  } catch (e) {
    console.error("[font] 抓取失败", rel, e && e.message);
    res.writeHead(502, { "Cache-Control": "no-store" });
    res.end();
    return true;
  }
}

// 命中原文件就发；没有扩展名的路径回落 index.html（交给前端路由）
function tryServeStatic(req, res, pathname) {
  let rel;
  try {
    rel = decodeURIComponent(pathname);
  } catch {
    return false;
  }
  if (rel === "/" || rel === "") rel = "/index.html";

  const target = path.join(PUBLIC_DIR, path.normalize(rel));
  if (!target.startsWith(PUBLIC_DIR)) return false;

  // 目录式地址（/download、/download/）直接给目录里的 index.html。
  // 否则会落进 Flutter 首页，用户在微信里看到的是 App 界面，不是安装页。
  if (!path.extname(rel)) {
    const dirTarget = path.join(PUBLIC_DIR, path.normalize(rel.replace(/\/+$/g, "")));
    if (
      dirTarget.startsWith(PUBLIC_DIR) &&
      fs.existsSync(dirTarget) &&
      fs.statSync(dirTarget).isDirectory()
    ) {
      const dirIndex = path.join(dirTarget, "index.html");
      if (fs.existsSync(dirIndex)) {
        sendFile(req, res, dirIndex);
        return true;
      }
    }
  }

  let file = target;
  if (!fs.existsSync(file) || !fs.statSync(file).isFile()) {
    if (path.extname(rel)) return false;
    file = path.join(PUBLIC_DIR, "index.html");
    if (!fs.existsSync(file)) return false;
  }

  sendFile(req, res, file);
  return true;
}

// 平台注入的 PORT 可能是纯端口号，也可能是 host:port；取最后一段并容错 NaN。
function resolvePort(raw) {
  const n = Number(String(raw || "").split(":").pop());
  return Number.isFinite(n) && n > 0 ? n : 10000;
}
const PORT = resolvePort(process.env.PORT);
console.log(`[start] PORT=${process.env.PORT ?? "(unset)"} listen=${PORT}`);
console.log(`[start] 静态目录 ${PUBLIC_DIR} ${fs.existsSync(PUBLIC_DIR) ? "(已就绪)" : "(缺失，仅接口模式)"}`);

const server = http.createServer(async (req, res) => {
  const pathname = String(req.url || "/").split("?")[0];

  // 支付宝支付路由：在 body 被统一缓冲之前拦截，由 CJS 支付模块自行读取原始请求流
  if (paymentRoutes && pathname.startsWith("/api/pay/")) {
    if (req.method === "OPTIONS") {
      res.writeHead(204, {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "Content-Type, Authorization, X-Admin-Token",
        "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
      });
      res.end();
      return;
    }
    try {
      const payUrl = new URL(req.url, `http://${req.headers.host || "localhost"}`);
      const handled = await paymentRoutes.handle(globalThis.__paymentCtx, req, res, pathname, payUrl);
      if (handled) return;
    } catch (e) {
      console.error("[pay] 路由异常：", e && e.message);
      if (!res.headersSent) {
        res.writeHead(500, { "Content-Type": "application/json; charset=utf-8" });
        res.end(JSON.stringify({ message: "支付服务异常，请稍后再试" }));
      }
      return;
    }
  }

  // 页面与静态资源优先；接口路径继续走业务路由
  if (!isApiPath(pathname) && (req.method === "GET" || req.method === "HEAD")) {
    try {
      if (await tryServeGstaticFont(req, res, pathname)) return;
      if (tryServeStatic(req, res, pathname)) return;
    } catch (e) {
      console.error("[static] 读取失败：", e);
    }
  }

  const chunks = [];
  for await (const c of req) chunks.push(c);
  const body = Buffer.concat(chunks);

  const request = new Request(`http://${req.headers.host || "localhost"}${req.url}`, {
    method: req.method || "GET",
    headers: req.headers,
    body: ["GET", "HEAD"].includes(req.method || "GET") ? undefined : body,
  });

  try {
    const response = await handler.handle(request);
    res.statusCode = response.status;
    response.headers.forEach((value, key) => res.setHeader(key, value));
    // 视频这类大响应直接流式转发；攒成整块再发会让播放器一直等首帧
    if (response.body) {
      Readable.fromWeb(response.body).pipe(res);
    } else {
      res.end();
    }
  } catch (e) {
    console.error("[server] 未处理异常：", e);
    res.writeHead(500, { "Content-Type": "application/json; charset=utf-8" });
    res.end(JSON.stringify({ message: "服务异常，请稍后再试" }));
  }
});

server.listen(PORT, "0.0.0.0", () => {
  console.log(`Hi, Swifties API → http://0.0.0.0:${PORT}`);
});

// 未决支付订单补偿扫描：启动 5 秒后一次，之后每分钟一次（主动查单兜底，不依赖异步通知）
if (paymentRoutes) {
  const sweep = () => {
    paymentRoutes
      .sweepPending(paymentDb, savePaymentDb)
      .catch((e) => console.error("[pay-sweep] 扫描失败：", e && e.message));
  };
  setTimeout(sweep, 5000);
  setInterval(sweep, 60_000).unref();
}
