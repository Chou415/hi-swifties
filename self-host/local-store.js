// 本地磁盘存储适配器：给自托管用（自己的云服务器 / 家里的电脑），不依赖 GitHub。
// 存法：
//   key === "db"      -> <DATA_DIR>/db.json
//   key 含 "/" 的      -> <DATA_DIR>/blobs/<key>（图片、视频分片等）
// 写入用「临时文件 + rename」，避免进程被杀时留下半截文件。

import path from "node:path";
import fsp from "node:fs/promises";

const DATA_DIR = process.env.DATA_DIR || path.join(process.cwd(), "data");
const CACHE_TTL = 5_000;
const cache = new Map(); // key -> { value, at }

function fileFor(key) {
  if (key === "db") return path.join(DATA_DIR, "db.json");
  // 只保留安全字符，防止 ../ 越权写文件
  const safe = String(key)
    .split("/")
    .map((seg) => seg.replace(/[^A-Za-z0-9._-]/g, "_"))
    .join("/");
  return path.join(DATA_DIR, "blobs", safe);
}

export async function get(key) {
  const now = Date.now();
  const hit = cache.get(key);
  if (hit && now - hit.at < CACHE_TTL) return hit.value;

  try {
    const text = await fsp.readFile(fileFor(key), "utf8");
    cache.set(key, { value: text, at: now });
    return text;
  } catch (e) {
    // ENOENT：没有这个文件；EISDIR：这个名字被分片目录占用了（大图切片存储）
    // 两种都算「主 key 不存在」，交给上层回落到 part-*/meta 拼装
    if (e && (e.code === "ENOENT" || e.code === "EISDIR" || e.code === "ENOTDIR")) {
      cache.set(key, { value: null, at: now });
      return null;
    }
    throw e;
  }
}

const queues = new Map(); // key -> Promise，同一个 key 串行写

export async function set(key, value) {
  cache.set(key, { value, at: Date.now() });

  const file = fileFor(key);
  const prev = queues.get(key) || Promise.resolve();
  const run = prev.then(async () => {
    await fsp.mkdir(path.dirname(file), { recursive: true });
    const tmp = `${file}.tmp-${process.pid}`;
    await fsp.writeFile(tmp, typeof value === "string" ? value : Buffer.from(value));
    await fsp.rename(tmp, file); // 原子替换，读的人不会看到半截文件
  });

  queues.set(key, run.catch(() => {}));
  return run;
}

export function storageInfo() {
  return { type: "local", dir: DATA_DIR };
}
