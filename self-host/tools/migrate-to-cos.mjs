// 把本地盘上的 blobs 原样搬到 COS。key 与本地文件名一致，内容都是同一个 base64 文本，
// 所以搬完直接 STORAGE=cos 重启就能对上，不用改任何业务数据。
//
// 用法（在 /opt/hi-swifties 下，且 COS_* 环境变量已配好）：
//   node tools/migrate-to-cos.mjs
//
// 只上传、不删除本地文件；重复跑会覆盖同名对象，幂等。

import fs from "node:fs/promises";
import path from "node:path";
import { set, storageInfo } from "../cos-store.js";

const DATA_DIR = process.env.DATA_DIR || "/opt/hi-swifties/data";
const BLOB_DIR = path.join(DATA_DIR, "blobs");

async function walk(dir, prefix = "") {
  const out = [];
  let entries = [];
  try {
    entries = await fs.readdir(dir, { withFileTypes: true });
  } catch (e) {
    return out;
  }
  for (const ent of entries) {
    const full = path.join(dir, ent.name);
    const key = prefix ? `${prefix}/${ent.name}` : ent.name;
    if (ent.isDirectory()) {
      out.push(...(await walk(full, key)));
    } else if (ent.isFile() && !ent.name.includes(".tmp-")) {
      out.push({ key, full });
    }
  }
  return out;
}

async function main() {
  console.log("[migrate] 目标", storageInfo());
  const files = await walk(BLOB_DIR);
  console.log(`[migrate] 待上传 ${files.length} 个文件`);
  let done = 0;
  for (const f of files) {
    const text = await fs.readFile(f.full, "utf8");
    await set(f.key, text);
    done += 1;
    if (done % 50 === 0 || done === files.length) {
      console.log(`[migrate] ${done}/${files.length}`);
    }
  }
  // db.json 单独放，key 固定是 "db"
  const dbFile = path.join(DATA_DIR, "db.json");
  try {
    const db = await fs.readFile(dbFile, "utf8");
    await set("db", db);
    console.log("[migrate] db 已上传");
  } catch (e) {
    console.log("[migrate] 没找到 db.json，跳过");
  }
  console.log("[migrate] 完成，可以改 STORAGE=cos 重启了");
}

main().catch((e) => {
  console.error("[migrate] 失败", e && e.message);
  process.exit(1);
});
