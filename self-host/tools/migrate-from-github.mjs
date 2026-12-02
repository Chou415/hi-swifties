// 把线上私有数据仓（db.json + blobs/）整个拉到本机 data 目录，用于从 Antideploy 迁到自托管。
//
// 用法：
//   GH_DATA_TOKEN=ghp_xxx node tools/migrate-from-github.mjs
// 可选：
//   GH_DATA_REPO=Chou415/hi-swifties-data
//   GH_DATA_BRANCH=main
//   GH_DATA_FILE=db.json
//   DATA_DIR=./data
//
// 脚本会先写 db.json，再逐张拉 images/videos 的分块文件，最后打印数量对账。

import path from "node:path";
import fsp from "node:fs/promises";

const TOKEN = process.env.GH_DATA_TOKEN || "";
const REPO = process.env.GH_DATA_REPO || "Chou415/hi-swifties-data";
const BRANCH = process.env.GH_DATA_BRANCH || "main";
const DB_FILE = process.env.GH_DATA_FILE || "db.json";
const DATA_DIR = process.env.DATA_DIR || path.join(process.cwd(), "data");

if (!TOKEN) {
  console.error("缺少 GH_DATA_TOKEN：去 GitHub → Settings → Developer settings → Fine-grained tokens 建一个，");
  console.error("只给 " + REPO + " 的 Contents 读权限就够了。");
  process.exit(1);
}

const api = (p) => `https://api.github.com/repos/${REPO}/contents/${p}?ref=${BRANCH}`;
const headers = {
  Authorization: `Bearer ${TOKEN}`,
  Accept: "application/vnd.github+json",
};

async function fetchJson(url) {
  const r = await fetch(url, { headers });
  if (!r.ok) throw new Error(`${r.status} ${url}`);
  return r.json();
}

async function download(file) {
  // 私有仓库不能直接访问 download_url，得带 token 走 API
  const r = await fetch(api(file.path), { headers });
  if (!r.ok) throw new Error(`下载失败 ${file.path}：${r.status}`);
  const j = await r.json();
  // 小于 1MB 时 contents API 直接给 base64
  if (j.content) return Buffer.from(j.content, "base64");
  // 大文件只给 download_url，带 token 再取一次原文
  if (j.download_url) {
    const raw = await fetch(j.download_url, { headers });
    if (!raw.ok) throw new Error(`取内容失败 ${file.path}：${raw.status}`);
    return Buffer.from(await raw.arrayBuffer());
  }
  throw new Error(`没有内容：${file.path}`);
}

async function write(key, buf) {
  const target = path.join(DATA_DIR, "blobs", key);
  await fsp.mkdir(path.dirname(target), { recursive: true });
  await fsp.writeFile(target, buf);
}

async function main() {
  console.log(`数据仓：${REPO}@${BRANCH}  →  ${DATA_DIR}`);

  // 1) db.json
  const dbUrl = `https://api.github.com/repos/${REPO}/contents/${DB_FILE}?ref=${BRANCH}`;
  const dbRes = await fetch(dbUrl, { headers });
  if (!dbRes.ok) throw new Error(`读 ${DB_FILE} 失败：${dbRes.status}`);
  const dbJson = await dbRes.json();
  let dbBuf;
  if (dbJson.content) {
    dbBuf = Buffer.from(dbJson.content, "base64");
  } else {
    const raw = await fetch(dbJson.download_url, { headers });
    dbBuf = Buffer.from(await raw.arrayBuffer());
  }
  await fsp.mkdir(DATA_DIR, { recursive: true });
  await fsp.writeFile(path.join(DATA_DIR, "db.json"), dbBuf);

  const parsed = JSON.parse(dbBuf.toString("utf8"));
  console.log(`db.json 已写入：${(dbBuf.length / 1024).toFixed(1)}KB，用户 ${parsed.users?.length ?? 0}，帖子 ${parsed.posts?.length ?? 0}，视频 ${parsed.videos?.length ?? 0}`);

  // 2) blobs/ 下的所有文件（分页拉目录）
  let page = 1;
  let total = 0;
  for (;;) {
    const list = await fetchJson(`https://api.github.com/repos/${REPO}/contents/blobs?ref=${BRANCH}&per_page=1000&page=${page}`);
    if (!Array.isArray(list) || list.length === 0) break;
    for (const item of list) {
      if (item.type !== "file") continue;
      const key = item.path.replace(/^blobs\//, "");
      const buf = await download(item);
      await write(key, buf);
      total += 1;
      if (total % 20 === 0) console.log(`  已拉 ${total} 个文件…`);
    }
    if (list.length < 1000) break;
    page += 1;
  }

  console.log(`完成：blobs 共 ${total} 个文件已写入 ${path.join(DATA_DIR, "blobs")}`);
  console.log("下一步：STORAGE=local DATA_DIR=./data node server.js");
}

main().catch((e) => {
  console.error("迁移失败：", e.message);
  process.exit(1);
});
