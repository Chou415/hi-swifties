// 持久化存储适配器：把数据写进私有 GitHub 仓库，避免 Render 本地磁盘重启即丢。
// db.json 存仓库根目录；其它键（图片/视频 base64）存 blobs/<key> 子目录。
// core.js 只感知 get(key) / set(key, value)，不关心底层是 Blob 还是 Git。

const TOKEN = (globalThis.__env && globalThis.__env.GH_DATA_TOKEN) || (typeof process !== "undefined" && process.env.GH_DATA_TOKEN) || "";
const REPO = (globalThis.__env && globalThis.__env.GH_DATA_REPO) || (typeof process !== "undefined" && process.env.GH_DATA_REPO) || "Chou415/hi-swifties-data";
const BRANCH = (globalThis.__env && globalThis.__env.GH_DATA_BRANCH) || (typeof process !== "undefined" && process.env.GH_DATA_BRANCH) || "main";
const DB_FILE = (globalThis.__env && globalThis.__env.GH_DATA_FILE) || (typeof process !== "undefined" && process.env.GH_DATA_FILE) || "db.json";

const cache = new Map(); // key -> { value, at }
const CACHE_TTL = 30_000;

function pathFor(key) {
  return key === "db" ? DB_FILE : `blobs/${key}`;
}

function apiFor(key) {
  return `https://api.github.com/repos/${REPO}/contents/${pathFor(key)}`;
}

async function ghGet(key) {
  const r = await fetch(apiFor(key), {
    headers: { Authorization: `Bearer ${TOKEN}`, Accept: "application/vnd.github+json" },
  });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`GitHub 读取失败：${r.status}`);
  const j = await r.json();
  // 小文件：contents API 把内容放在 content（base64 包裹）里，解一层还原原文。
  if (j.content) return decodeURIComponent(escape(atob(j.content)));
  // 大文件（视频分片、大图）：contents API 不下发 content 字段，
  // 回退到 raw download_url 直接拉原文，这里不能再做 base64 解码。
  if (j.download_url) {
    const raw = await fetch(j.download_url, {
      headers: { Authorization: `Bearer ${TOKEN}` },
    });
    if (!raw.ok) throw new Error(`GitHub raw 读取失败：${raw.status}`);
    return await raw.text();
  }
  return null;
}

async function ghSet(key, content) {
  let sha = null;
  const head = await fetch(apiFor(key), {
    headers: { Authorization: `Bearer ${TOKEN}`, Accept: "application/vnd.github+json" },
  });
  if (head.ok) sha = (await head.json()).sha;

  const body = {
    message: `${key} update`,
    branch: BRANCH,
    content: btoa(unescape(encodeURIComponent(content))),
  };
  if (sha) body.sha = sha;

  const w = await fetch(apiFor(key), {
    method: "PUT",
    headers: {
      Authorization: `Bearer ${TOKEN}`,
      Accept: "application/vnd.github+json",
      "Content-Type": "application/json",
    },
    body: JSON.stringify(body),
  });
  if (!w.ok) throw new Error(`GitHub 写入失败：${w.status}`);
}

const pending = new Map(); // key -> debounce timer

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
  // 防抖：合并 800ms 内的多次写入，避免一次操作刷好几次 Git 提交
  if (pending.has(key)) clearTimeout(pending.get(key));
  await new Promise((resolve) => {
    const t = setTimeout(async () => {
      pending.delete(key);
      try {
        await ghSet(key, value);
      } catch (e) {
        console.error(`[data-store] ${key} 写入仓库失败：`, e);
      }
      resolve();
    }, 800);
    pending.set(key, t);
  });
}
