// 持久化存储适配器：把数据写进私有 GitHub 仓库，避免 Render 本地磁盘重启即丢。
// db.json 存仓库根目录；其它键（图片/视频 base64）存 blobs/<key> 子目录。
// core.js 只感知 get(key) / set(key, value)，不关心底层是 Blob 还是 Git。
//
// 可靠性约定（2026-12 修）：
// 1. set() 必须等真正写进 GitHub 才 resolve；写失败要 reject，让接口返回 5xx，
//    绝不能再出现“接口返回成功、数据其实没落盘”的假成功。
// 2. 同一 key 的并发写入合并成一次，但所有等待者都要被 settle。
// 3. GitHub 409/422（sha 过期）时重新取 sha 重试，最多 4 次。

const TOKEN = (globalThis.__env && globalThis.__env.GH_DATA_TOKEN) || (typeof process !== "undefined" && process.env.GH_DATA_TOKEN) || "";
const REPO = (globalThis.__env && globalThis.__env.GH_DATA_REPO) || (typeof process !== "undefined" && process.env.GH_DATA_REPO) || "Chou415/hi-swifties-data";
const BRANCH = (globalThis.__env && globalThis.__env.GH_DATA_BRANCH) || (typeof process !== "undefined" && process.env.GH_DATA_BRANCH) || "main";
const DB_FILE = (globalThis.__env && globalThis.__env.GH_DATA_FILE) || (typeof process !== "undefined" && process.env.GH_DATA_FILE) || "db.json";

const cache = new Map(); // key -> { value, at }
const CACHE_TTL = 15_000;

function pathFor(key) {
  return key === "db" ? DB_FILE : `blobs/${key}`;
}

function apiFor(key) {
  return `https://api.github.com/repos/${REPO}/contents/${pathFor(key)}`;
}

function authHeaders(extra = {}) {
  return { Authorization: `Bearer ${TOKEN}`, Accept: "application/vnd.github+json", ...extra };
}

async function ghGet(key) {
  const r = await fetch(apiFor(key), { headers: authHeaders() });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`GitHub 读取失败：${r.status}`);
  const j = await r.json();
  // 小文件：contents API 把内容放在 content（base64 包裹）里，解一层还原原文。
  if (j.content) return decodeURIComponent(escape(atob(j.content)));
  // 大文件（视频分片、大图）：contents API 不下发 content 字段，
  // 回退到 raw download_url 直接拉原文，这里不能再做 base64 解码。
  if (j.download_url) {
    const raw = await fetch(j.download_url, { headers: authHeaders() });
    if (!raw.ok) throw new Error(`GitHub raw 读取失败：${raw.status}`);
    return await raw.text();
  }
  return null;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function ghSet(key, content) {
  let lastErr = null;

  for (let attempt = 0; attempt < 4; attempt++) {
    // 每轮都重新取 sha：上一轮 409 说明 main 已经变了，旧 sha 不能再用。
    let sha = null;
    const head = await fetch(apiFor(key), { headers: authHeaders() });
    if (head.ok) {
      sha = (await head.json()).sha;
    } else if (head.status !== 404) {
      throw new Error(`GitHub 读取 sha 失败：${head.status}`);
    }

    const body = {
      message: `${key} update`,
      branch: BRANCH,
      content: btoa(unescape(encodeURIComponent(content))),
    };
    if (sha) body.sha = sha;

    const w = await fetch(apiFor(key), {
      method: "PUT",
      headers: authHeaders({ "Content-Type": "application/json" }),
      body: JSON.stringify(body),
    });

    if (w.ok) return;

    const text = await w.text().catch(() => "");
    lastErr = new Error(`GitHub 写入失败：${w.status} ${text.slice(0, 200)}`);

    // 409 冲突 / 422 校验失败（多是 sha 不匹配）：退避后重来，其它错误直接抛。
    if (w.status !== 409 && w.status !== 422 && w.status !== 500 && w.status !== 502) {
      throw lastErr;
    }
    await sleep(300 * (attempt + 1));
  }

  throw lastErr || new Error("GitHub 写入失败：重试次数用尽");
}

const pending = new Map(); // key -> { value, waiters: [{resolve,reject}], timer }
const WRITE_DELAY = 200;

export async function get(key) {
  const now = Date.now();
  const hit = cache.get(key);
  if (hit && now - hit.at < CACHE_TTL) return hit.value;
  const raw = await ghGet(key);
  cache.set(key, { value: raw, at: now });
  return raw;
}

export async function set(key, value) {
  cache.set(key, { value, at: Date.now() });

  return new Promise((resolve, reject) => {
    let q = pending.get(key);
    if (!q) {
      q = { value, waiters: [], timer: null };
      pending.set(key, q);
    }
    q.value = value;
    q.waiters.push({ resolve, reject });

    if (q.timer) clearTimeout(q.timer);
    q.timer = setTimeout(() => {
      pending.delete(key);
      const payload = q.value;
      const waiters = q.waiters;
      ghSet(key, payload).then(
        () => waiters.forEach((w) => w.resolve()),
        (e) => {
          // 写失败：缓存作废，避免下一次读拿到没落盘的假数据。
          cache.delete(key);
          waiters.forEach((w) => w.reject(e));
        },
      );
    }, WRITE_DELAY);
  });
}

/// 健康检查用：报告数据仓是否配置齐全（不暴露 token）。
export function storageInfo() {
  return { repo: REPO, branch: BRANCH, file: DB_FILE, hasToken: Boolean(TOKEN) };
}
