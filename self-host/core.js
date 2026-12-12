// Hi, Swifties 后端 · Render 常驻 Node 服务
// 路由与 Netlify 函数版一致；存储由注入的 storage 适配器提供（get/set 两个异步方法）。

function envGet(name, fallback) {
  const env = (typeof globalThis !== "undefined" && globalThis.__env) ||
    (typeof process !== "undefined" && process.env) || {};
  return env[name] != null ? env[name] : fallback;
}

const INVITE_FREE = envGet("INVITE_FREE") === "1";
const SURVEY_KEY = envGet("SURVEY_KEY", "swifties-survey-2026");
const ADMIN_PASS = envGet("ADMIN_PASS", "swifties-survey-2026");  // 审核台初始密码，可在页面里改
const CLAIM_TOKEN = envGet("CLAIM_TOKEN", "swifties2026");   // 邀请码自助领取口令，发码时告诉测试者

// —— 防破坏：注册限流 + 敏感词（都可用环境变量调，默认宽松）——
const REG_RATE_MAX = Number(envGet("REG_RATE_MAX", "8")) || 8;      // 同一 IP 每小时最多注册几次
const REG_RATE_WINDOW = 60 * 60 * 1000;
const BAN_WORDS = String(envGet("BAN_WORDS", ""))
  .split(",")
  .map((w) => w.trim())
  .filter(Boolean);
const regHits = new Map(); // ip -> [timestamp]

function clientIp(req) {
  const fwd = String(req.headers.get("x-forwarded-for") || "").split(",")[0].trim();
  return fwd || String(req.headers.get("x-real-ip") || "") || "unknown";
}

function regRateLimited(ip) {
  const now = Date.now();
  const list = (regHits.get(ip) || []).filter((t) => now - t < REG_RATE_WINDOW);
  regHits.set(ip, list);
  if (list.length >= REG_RATE_MAX) return true;
  list.push(now);
  if (regHits.size > 5000) regHits.clear();
  return false;
}

function hitBanWord(text) {
  if (!BAN_WORDS.length) return null;
  const s = String(text || "").toLowerCase();
  return BAN_WORDS.find((w) => s.includes(w.toLowerCase())) || null;
}

function bannedBlock(user) {
  if (user && user.banned) {
    return json403({ code: "BANNED", message: "账号已被停用，如有疑问请联系站长" });
  }
  return null;
}

function json403(payload) {
  return json(403, payload);
}

// 把 ISO 时间格式化成中文相对时间：刚刚 / 5 分钟前 / 3 小时前 / 昨天 21:30 / 11月30日 / 2025年11月30日
function relTime(iso, now = Date.now()) {
  if (!iso) return "";
  const t = Date.parse(iso);
  if (!Number.isFinite(t)) return "";
  const diff = Math.max(0, now - t);
  const min = 60 * 1000;
  const hour = 60 * min;
  const day = 24 * hour;
  if (diff < min) return "刚刚";
  if (diff < hour) return `${Math.floor(diff / min)} 分钟前`;
  if (diff < day) return `${Math.floor(diff / hour)} 小时前`;
  const d = new Date(t);
  const nowD = new Date(now);
  const hm = `${String(d.getHours()).padStart(2, "0")}:${String(d.getMinutes()).padStart(2, "0")}`;
  const sameYear = d.getFullYear() === nowD.getFullYear();
  const todayStart = new Date(nowD.getFullYear(), nowD.getMonth(), nowD.getDate()).getTime();
  if (t >= todayStart - day) return `昨天 ${hm}`;
  if (sameYear) return `${d.getMonth() + 1}月${d.getDate()}日`;
  return `${d.getFullYear()}年${d.getMonth() + 1}月${d.getDate()}日`;
}

// 读取时统一把 time 换成真实相对时间：库里存的一直是写死的「刚刚」
function withRelTime(item) {
  if (!item) return item;
  const rel = relTime(item.createdAt);
  return rel ? { ...item, time: rel } : item;
}

// 长视频按 8MB 分片存进数据仓（令牌只有 contents 权限），播放时按 Range 拼回来
const VIDEO_PART_SIZE = 8 * 1024 * 1024;

// ——— HEVC/.mov 自动转 H.264 ———
// iPhone 相册直出 HEVC 编码的 .mov：Safari 能播，安卓 Chrome 黑屏。
// 上传完在后台排队转码，转好把 meta 换成 video/mp4；转码期间照旧能播（Safari）。
// 转码在模块级函数里跑，需要拿到 createHandler 里的 storage
let activeStorage = null;
const transcodeSeen = new Set();
let transcodeChain = Promise.resolve();

// 串行执行（1 核机器同时转两个会互相拖死），调用方 await 它才返回地址，
// 这样客户端拿到的链接一开始就是 H.264，不会出现「先能播后黑屏」。
function queueTranscode(u, size) {
  if (transcodeSeen.has(u)) return transcodeChain;
  transcodeSeen.add(u);
  transcodeChain = transcodeChain
    .then(() => transcodeToMp4(u, size))
    .catch((e) => {
      console.error("[transcode] 失败", u, e && e.message);
    });
  return transcodeChain;
}

async function transcodeToMp4(u, size) {
  const { execFile } = await import("node:child_process");
  const fsp = await import("node:fs/promises");
  const os = await import("node:os");
  const nodePath = await import("node:path");

  const parts = Math.ceil(size / VIDEO_PART_SIZE);
  const chunks = [];
  for (let i = 0; i < parts; i++) {
    const b = await loadBlob(activeStorage, `videos/${u}/part-${i}`);
    if (!b) throw new Error(`缺第 ${i} 片`);
    chunks.push(b);
  }
  const src = Buffer.concat(chunks);

  const tmpDir = nodePath.join(os.tmpdir(), "hs-transcode");
  await fsp.mkdir(tmpDir, { recursive: true });
  const inFile = nodePath.join(tmpDir, `${u}.src`);
  const outFile = nodePath.join(tmpDir, `${u}.mp4`);
  await fsp.writeFile(inFile, src);

  // 先探一下：已经是 H.264 / yuv420p / 720p 以内的，只做一次 remux 把 moov 挪到前面，
  // 几秒钟搞定，不浪费 CPU 重新编码。
  let probe = null;
  try {
    probe = await new Promise((resolve, reject) => {
      execFile(
        "ffprobe",
        ["-v", "error", "-select_streams", "v:0", "-show_entries", "stream=codec_name,pix_fmt,width,height", "-of", "json", inFile],
        { timeout: 20000 },
        (err, stdout) => (err ? reject(err) : resolve(JSON.parse(stdout || "{}"))),
      );
    });
  } catch (e) {
    console.error("[transcode] 探测失败，直接转码", u, e && e.message);
  }
  const vs = (probe && probe.streams && probe.streams[0]) || {};
  const w = Number(vs.width || 0);
  const h = Number(vs.height || 0);
  const longSide = Math.max(w, h);
  const compliant = vs.codec_name === "h264" && vs.pix_fmt === "yuv420p" && longSide > 0 && longSide <= 1280;

  const run = (args) =>
    new Promise((resolve, reject) => {
      execFile("ffmpeg", args, { timeout: 600000, maxBuffer: 2 * 1024 * 1024 }, (err) => (err ? reject(err) : resolve()));
    });

  if (compliant) {
    await run(["-y", "-i", inFile, "-c", "copy", "-movflags", "+faststart", outFile]);
  } else {
    // 统一成 720p 级别的 H.264：安卓/iOS/网页都能播，体积也小一截。
    let tw = 0, th = 0;
    if (w > 0 && h > 0) {
      const scale = Math.min(1, 1280 / longSide);
      tw = Math.max(2, Math.round((w * scale) / 2) * 2);
      th = Math.max(2, Math.round((h * scale) / 2) * 2);
    }
    const vf = tw && th
      ? `scale=${tw}:${th}:flags=lanczos,format=yuv420p`
      : "scale='min(1280,iw)':-2:flags=lanczos,format=yuv420p";
    await run([
      "-y", "-i", inFile,
      "-vf", vf,
      "-c:v", "libx264", "-preset", "veryfast", "-crf", "26",
      "-profile:v", "main", "-level", "3.1",
      "-maxrate", "2500k", "-bufsize", "5000k",
      "-threads", "1",
      "-fpsmax", "30",
      "-c:a", "aac", "-b:a", "96k", "-ac", "2",
      "-movflags", "+faststart",
      outFile,
    ]);
  }

  const out = await fsp.readFile(outFile);
  const newParts = Math.ceil(out.length / VIDEO_PART_SIZE);
  for (let i = 0; i < newParts; i++) {
    const slice = out.subarray(i * VIDEO_PART_SIZE, Math.min((i + 1) * VIDEO_PART_SIZE, out.length));
    dropBlob(`videos/${u}/part-${i}`);
    await activeStorage.set(`videos/${u}/part-${i}`, bytesToBase64(slice));
  }
  dropBlob(`videos/${u}/meta`);
  await activeStorage.set(
    `videos/${u}/meta`,
    JSON.stringify({ size: out.length, parts: newParts, mime: "video/mp4", ext: "mp4", transcoded: true, codec: "h264", faststart: true }),
  );
  await fsp.rm(inFile, { force: true });
  await fsp.rm(outFile, { force: true });
  console.log(`[transcode] ${u} ${size} -> ${out.length} (${compliant ? "remux" : "720p"})`);
}

const MAX_VIDEO_TOTAL = 60 * 1024 * 1024;

/// 按文件头判断真实图片格式：客户端可能传 HEIC 却叫 .jpg，
/// 只信 mime 会把整张图存成别的端读不出来的文件。
function sniffImageMime(bytes) {
  // HEIC/HEIF：ftyp 盒子里品牌是 heic/heif/mif1/msf1
  if (bytes.length >= 12) {
    const brand = String.fromCharCode(bytes[8], bytes[9], bytes[10], bytes[11]);
    if (["heic", "heif", "heix", "mif1", "msf1"].includes(brand)) return "image/heic";
  }
  const b = bytes;
  if (b.length >= 3 && b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff) return "image/jpeg";
  if (b.length >= 8 && b[0] === 0x89 && b[1] === 0x50 && b[2] === 0x4e && b[3] === 0x47) return "image/png";
  if (b.length >= 12 && b[8] === 0x57 && b[9] === 0x45 && b[10] === 0x42 && b[11] === 0x50) return "image/webp";
  if (b.length >= 6 && b[0] === 0x47 && b[1] === 0x49 && b[2] === 0x46) return "image/gif";
  return "image/jpeg";
}

// ——— 上传图片规整：iPhone 十几 MB 的原图在服务端压成 1600px JPEG ———
// 客户端已经会缩一次，但 Web 端和 HEIC 常常漏网；这里做最后一道，保证
// 所有端拿到的都是同一种 JPEG，列表页也就不用每次下大图。
const IMG_KEEP_BYTES = 400 * 1024;

async function normalizeImageBytes(bytes) {
  const mime = sniffImageMime(bytes);
  const passthrough = { bytes, mime, ext: mime === "image/png" ? "png" : mime === "image/webp" ? "webp" : "jpg", changed: false };
  if (mime === "image/gif") return { ...passthrough, ext: "gif" };
  if (!mime.startsWith("image/")) throw Object.assign(new Error("不是图片"), { code: "NOT_IMAGE" });
  if (bytes.length <= IMG_KEEP_BYTES && mime !== "image/heic") return passthrough;

  const fsp = await import("node:fs/promises");
  const os = await import("node:os");
  const nodePath = await import("node:path");
  const { execFile } = await import("node:child_process");
  const tmpDir = nodePath.join(os.tmpdir(), "hs-img");
  await fsp.mkdir(tmpDir, { recursive: true });
  const tag = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const inFile = nodePath.join(tmpDir, `${tag}.src`);
  const outFile = nodePath.join(tmpDir, `${tag}.jpg`);
  await fsp.writeFile(inFile, bytes);
  try {
    await new Promise((resolve, reject) => {
      execFile(
        "ffmpeg",
        ["-y", "-i", inFile, "-vf", "scale='min(1600,iw)':-2", "-q:v", "4", "-pix_fmt", "yuvj420p", "-f", "mjpeg", outFile],
        { timeout: 30000, maxBuffer: 2 * 1024 * 1024 },
        (err) => (err ? reject(err) : resolve()),
      );
    });
    const out = await fsp.readFile(outFile);
    if (out.length && (out.length < bytes.length || mime === "image/heic")) {
      return { bytes: new Uint8Array(out), mime: "image/jpeg", ext: "jpg", changed: true };
    }
  } catch (e) {
    if (mime === "image/heic") throw Object.assign(new Error("HEIC 照片转码失败"), { code: "HEIC_UNSUPPORTED" });
    console.error("[img] 规整失败", e && e.message);
  } finally {
    await fsp.rm(inFile, { force: true });
    await fsp.rm(outFile, { force: true });
  }
  return passthrough;
}

// 缩略图宽度分档：客户端传什么都夹到这几档，避免缓存被 ?w=481 这类值打散
const THUMB_WIDTHS = [240, 360, 480, 720, 960, 1440];
function thumbBucket(raw) {
  const n = Number(raw);
  if (!Number.isFinite(n) || n <= 0) return 0;
  return THUMB_WIDTHS.find((w) => w >= n) || 960;
}

// 读回一张上传图的完整字节（兼容单文件与分片两种存法）
async function loadUploadBytes(storage, name) {
  const single = await loadBlob(storage, `uploads/${name}`);
  if (single) return single;
  const rawMeta = await storage.get(`uploads/${name}/meta`);
  if (!rawMeta) return null;
  let meta;
  try {
    meta = JSON.parse(typeof rawMeta === "string" ? rawMeta : new TextDecoder().decode(rawMeta));
  } catch {
    return null;
  }
  const parts = Number(meta.parts || 0);
  const size = Number(meta.size || 0);
  const buf = new Uint8Array(size);
  let at = 0;
  for (let i = 0; i < parts; i++) {
    const piece = await loadBlob(storage, `uploads/${name}/part-${i}`);
    if (!piece) return null;
    buf.set(piece, at);
    at += piece.length;
  }
  return buf.subarray(0, at);
}

// 按需生成并缓存缩略图：第一次请求付一次 ffmpeg 的代价，之后都是读文件
async function getOrMakeThumb(storage, name, width) {
  const fsp = await import("node:fs/promises");
  const os = await import("node:os");
  const nodePath = await import("node:path");
  const { execFile } = await import("node:child_process");
  const dir = nodePath.join(process.env.DATA_DIR || "/opt/hi-swifties/data", "thumbs");
  const out = nodePath.join(dir, `${name.replace(/[^A-Za-z0-9._-]/g, "_")}-${width}.jpg`);
  try {
    return await fsp.readFile(out);
  } catch (e) {
    if (e && e.code !== "ENOENT") throw e;
  }
  const src = await loadUploadBytes(storage, name);
  if (!src) return null;
  await fsp.mkdir(dir, { recursive: true });
  const tmpIn = nodePath.join(os.tmpdir(), `hs-thumb-${Date.now()}.src`);
  await fsp.writeFile(tmpIn, src);
  try {
    await new Promise((resolve, reject) => {
      execFile(
        "ffmpeg",
        ["-y", "-i", tmpIn, "-vf", `scale='min(${width},iw)':-2`, "-q:v", "5", "-f", "mjpeg", out],
        { timeout: 30000 },
        (err) => (err ? reject(err) : resolve()),
      );
    });
    return await fsp.readFile(out);
  } catch (e) {
    console.error("[thumb] 生成失败", name, e && e.message);
    return null;
  } finally {
    await fsp.rm(tmpIn, { force: true });
  }
}

// 上传完就先把常用的几档小图生成好（后台跑，不占上传响应）。
// 不然第一屏十几个用户同时刷到同一张新图，每个请求都要现场调一次 ffmpeg。
const PRIME_WIDTHS = [240, 360, 720];
function primeThumbs(storage, name) {
  const ext = (String(name).split(".").pop() || "").toLowerCase();
  if (!["jpg", "jpeg", "png", "webp"].includes(ext)) return;
  Promise.all(
    PRIME_WIDTHS.map((w) => getOrMakeThumb(storage, name, w).catch(() => null)),
  ).catch(() => {});
}

const ipLocateCache = new Map(); // ip -> { at, data }

// 取真实客户端 IP：优先 CDN/代理写进来的头，去掉 IPv6 的 ::ffff: 前缀
function clientIpOf(req) {
  const raw =
    req.headers.get("cf-connecting-ip") ||
    req.headers.get("x-real-ip") ||
    (req.headers.get("x-forwarded-for") || "").split(",")[0] ||
    "";
  const ip = String(raw).trim().replace(/^::ffff:/i, "");
  if (!/^\d{1,3}(\.\d{1,3}){3}$/.test(ip) && !/^[0-9a-fA-F:]{7,}$/.test(ip)) return "";
  if (ip === "127.0.0.1" || ip === "::1") return "";
  return ip;
}

function bytesToBase64(bytes) {
  let bin = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    bin += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
  }
  return btoa(bin);
}

const EMPTY = {
  users: [],
  posts: [],
  videos: [],
  stories: [],
  comments: [],
  follows: [],
  notifications: [],
  news: [],
  likes: {},
  bookmarks: {},
  invites: [],
  surveys: [],
  // 私信：{ id, from, to, text, createdAt, read }
  dms: [],
  // 鸣谢名单：{ id, name, role, note, tier, hidden, createdAt }
  supporters: [],
  // 线下活动：{ id, title, city, venue, startAt, capacity, requireApproval, hostId, status, ... }
  events: [],
  // 活动报名：{ id, eventId, userId, name, phone, status, code, checkedInAt, ... }
  eventRegs: [],
  // 猜歌 PK 成绩：{ id, userId, name, avatar, level, correct, total, timeSec, era, stage, weekKey, bestAt }
  guessScores: [],
};

// ——— 分片二进制缓存：base64 → bytes 只解一次，播放时不再重复付出解码开销 ———
const blobCache = new Map(); // key -> Uint8Array
let blobCacheBytes = 0;
const BLOB_CACHE_MAX = 96 * 1024 * 1024;

function b64ToBytes(raw) {
  const bin = atob(typeof raw === "string" ? raw : new TextDecoder().decode(raw));
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

function cacheLookup(key) {
  const hit = blobCache.get(key);
  if (!hit) return null;
  blobCache.delete(key);
  blobCache.set(key, hit); // 命中挪到队尾，算 LRU
  return hit;
}

// 写入后必须清掉解码缓存，否则同一个 key 会一直吐旧字节（转码后尤其致命）
function dropBlob(key) {
  const prev = blobCache.get(key);
  if (prev) {
    blobCacheBytes -= prev.length;
    blobCache.delete(key);
  }
}

function cacheStore(key, buf) {
  if (buf.length > BLOB_CACHE_MAX / 2) return buf;
  const prev = blobCache.get(key);
  if (prev) {
    blobCacheBytes -= prev.length;
    blobCache.delete(key);
  }
  blobCache.set(key, buf);
  blobCacheBytes += buf.length;
  while (blobCacheBytes > BLOB_CACHE_MAX && blobCache.size > 1) {
    const oldest = blobCache.keys().next().value;
    const gone = blobCache.get(oldest);
    blobCache.delete(oldest);
    blobCacheBytes -= gone.length;
  }
  return buf;
}

async function loadBlob(storage, key) {
  const hit = cacheLookup(key);
  if (hit) return hit;
  const raw = await storage.get(key);
  if (!raw) return null;
  return cacheStore(key, b64ToBytes(raw));
}

function parseRange(value, size) {
  const m = String(value || "").match(/bytes=(\d*)-(\d*)/);
  if (!m) return { start: 0, end: size - 1, status: 200 };
  let start = m[1] ? Number(m[1]) : 0;
  let end = m[2] ? Number(m[2]) : size - 1;
  if (!m[1] && m[2]) start = Math.max(0, size - Number(m[2]));
  end = Math.min(end, size - 1);
  if (!Number.isFinite(start) || start < 0) start = 0;
  if (start > end) return { start, end, status: 416 };
  return { start, end, status: 206 };
}

export function createHandler(storage) {
  activeStorage = storage;
  let db = structuredClone(EMPTY);
  let loaded = false;

  // 读失败必须抛出：以前吞掉异常会把 db 当成空库，之后任何一次写操作都会用空库覆盖线上数据。
  async function loadDb() {
    if (loaded) return db;
    const raw = await storage.get("db");
    if (raw) {
      const text = typeof raw === "string" ? raw : new TextDecoder().decode(raw);
      db = Object.assign(structuredClone(EMPTY), JSON.parse(text));
    }
    loaded = true;
    return db;
  }

  // 写库串行化：并发请求各自持有同一份内存 db，如果同时 saveDb 会互相覆盖。
  // 排队落盘，且每次落盘时取当时最新的 db 快照，避免把别的请求刚写进去的数据顶掉。
  let saveChain = Promise.resolve();

  function saveDb() {
    const run = saveChain.then(() => storage.set("db", JSON.stringify(db)));
    saveChain = run.catch(() => {}); // 单次失败不拖死后续写入
    return run; // 调用方仍能收到失败，交给外层返回 500
  }

  // —— 互动状态：点赞 / 收藏一律以「用户 id 数组」为唯一真相 ——
  // 以前用 post.likes 自增自减，和历史计数叠加后会和真实用户集合漂移，
  // 出现「点一次数字 +1、再点没减回去」「重进页面红心又灭了」这类怪象。
  function idList(map, key) {
    if (!Array.isArray(map[key])) map[key] = [];
    return map[key];
  }

  function postFlags(post, viewer) {
    const likes = Array.isArray(db.likes[`like:${post.id}`]) ? db.likes[`like:${post.id}`] : null;
    const marks = Array.isArray(db.bookmarks[`bookmark:${post.id}`]) ? db.bookmarks[`bookmark:${post.id}`] : null;
    // 有用户数组就以数组长度为准（自愈历史漂移）；没有则保留原计数
    if (likes) post.likes = likes.length;
    if (marks) post.bookmarks = marks.length;
    return {
      ...withRelTime(post),
      likes: post.likes || 0,
      bookmarks: post.bookmarks || 0,
      liked: viewer ? (likes || []).includes(viewer.id) : false,
      bookmarked: viewer ? (marks || []).includes(viewer.id) : false,
    };
  }

  function videoComments(videoId) {
    return (db.comments || []).filter((c) => c.postId === `video:${videoId}`);
  }

  function videoFlags(video, viewer) {
    const likes = Array.isArray(db.likes[`video:${video.id}`]) ? db.likes[`video:${video.id}`] : null;
    const marks = Array.isArray(db.bookmarks[`video:${video.id}`]) ? db.bookmarks[`video:${video.id}`] : null;
    return {
      ...withRelTime(video),
      plays: video.plays || 0,
      likes: likes ? likes.length : (video.likes || 0),
      bookmarks: marks ? marks.length : (video.bookmarks || 0),
      commentCount: videoComments(video.id).length,
      liked: viewer ? (likes || []).includes(viewer.id) : false,
      bookmarked: viewer ? (marks || []).includes(viewer.id) : false,
    };
  }

function uid() {
  return crypto.randomUUID();
}

async function hashPassword(password, salt) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(salt + password));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

/// 「Swiftie 号」：给每个账号一个 8 位数字 ID，方便搜人加好友。
/// 由账号 id 派生，不占库字段，老数据也立刻有号。
function sidOf(u) {
  const src = String((u && (u.id || u.email)) || "");
  let h = 2166136261;
  for (let i = 0; i < src.length; i++) {
    h ^= src.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return String(10000000 + (Math.abs(h) % 90000000));
}

function publicUser(u) {
  if (!u) return null;
  return {
    id: u.id,
    email: u.email,
    nickname: u.nickname,
    bio: u.bio || "",
    avatar: u.avatar || "",
    cover: u.cover || "",
    createdAt: u.createdAt,
    sid: sidOf(u),
    // 黄V资深创作者：站长审核通过后为 true
    creator: u.creatorStatus === "approved",
    creatorStatus: u.creatorStatus || null,
    creatorSince: u.creatorSince || null,
  };
}


const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "Content-Type, Authorization",
  "Access-Control-Allow-Methods": "GET,POST,PATCH,DELETE,OPTIONS",
};

function json(status, payload) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...CORS, "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
  });
}

async function readBody(req) {
  const raw = await req.text();
  if (!raw) return {};
  try {
    return JSON.parse(raw);
  } catch {
    throw new Error("JSON 解析失败");
  }
}

/// 邀请码归一化：转大写、去掉连字符/空格/下划线等所有非字母数字字符，
/// 避免复制时带符号或全角破折号导致误判「不正确」。
function normInviteCode(s) {
  return String(s || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
}

function currentUser(req) {
  const auth = req.headers.get("authorization") || "";
  const token = auth.replace(/^Bearer\s+/i, "").trim();
  if (!token) return null;
  return db.users.find((u) => u.token && u.token === token) || null;
}

function pushNotification(toUserId, type, text, payload) {
  if (!toUserId) return;
  db.notifications.unshift({
    id: uid(),
    userId: toUserId,
    type,
    text,
    payload: payload || {},
    read: false,
    createdAt: new Date().toISOString(),
  });
  if (db.notifications.length > 500) db.notifications.length = 500;
}

function authorOf(req) {
  const user = currentUser(req);
  return user
    ? { id: user.id, name: user.nickname, avatar: user.avatar || "" }
    : { id: "guest", name: "Swifties", avatar: "" };
}

const MIME = {
  png: "image/png",
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  webp: "image/webp",
  gif: "image/gif",
  mp4: "video/mp4",
  webm: "video/webm",
};

const MAX_UPLOAD = 5 * 1024 * 1024;
const MAX_IMAGE_UPLOAD = 12 * 1024 * 1024;
// GitHub contents API 单文件写不进去超过 ~1MB 的内容，超过就切片存
const IMG_INLINE_MAX = 600 * 1024;
// 视频走原始二进制上传：Netlify 请求体上限 6MB，留一点余量给 header
const MAX_VIDEO_UPLOAD = 4608 * 1024; // 4.5MB，实测 Netlify 请求体 4.8MB 左右被 413

  async function handle(req) {
  try {
    return await route(req);
  } catch (e) {
    console.error("[api] 未处理异常", e);
    const msg = String((e && (e.message || e.errorMessage || e)) || "");
    if (/blob/i.test(msg) || /token/i.test(msg)) {
      return json(503, { message: "存储暂时不可用，请稍后再试" });
    }
    return json(500, { message: "服务异常，请稍后再试" });
  }
}

async function route(req) {
  // 粉丝数：关注关系里 followingId 指向该用户的数量
  const followerCount = (userId) =>
    userId ? db.follows.filter((f) => f.followingId === userId).length : 0;

  await loadDb();
  const url = new URL(req.url);
  const route = url.pathname.replace(/\/+$/, "") || "/";

  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: { ...CORS, "Access-Control-Max-Age": "86400" } });
  }

  // ——— 账号 ———
  if (route === "/auth/register" && req.method === "POST") {
    if (regRateLimited(clientIp(req))) {
      return json(429, { message: "这个网络短时间内注册太频繁，休息一会儿再试" });
    }
    const body = await readBody(req);
    const email = String(body.email || "").trim().toLowerCase();
    const nickname = String(body.nickname || "").trim();
    const password = String(body.password || "");
    if (!email || !nickname || !password) return json(400, { message: "请填写完整注册信息" });
    if (password.length < 6) return json(400, { message: "密码至少 6 位" });
    if (db.users.some((u) => u.email === email)) return json(409, { message: "邮箱已注册" });

    let slot = null;
    if (!INVITE_FREE) {
      const inviteCode = normInviteCode(body.inviteCode || body.code || "");
      if (!inviteCode) return json(400, { message: "还需要内测邀请码" });
      slot = db.invites.find((i) => normInviteCode(i.code) === inviteCode);
      if (!slot) return json(400, { message: "邀请码不正确，请核对后重输" });
      if (slot.usedBy && !slot.reusable) return json(400, { message: "这个邀请码已经被用过了" });
    }

    const salt = [...crypto.getRandomValues(new Uint8Array(8))].map((b) => b.toString(16).padStart(2, "0")).join("");
    const user = {
      id: uid(),
      email,
      nickname,
      salt,
      passwordHash: await hashPassword(password, salt),
      token: [...crypto.getRandomValues(new Uint8Array(24))].map((b) => b.toString(16).padStart(2, "0")).join(""),
      bio: "",
      avatar: "",
      createdAt: new Date().toISOString(),
      inviteCode: slot ? slot.code : null,
    };
    if (slot && !slot.reusable) {
      slot.usedBy = user.id;
      slot.usedAt = new Date().toISOString();
    }
    db.users.push(user);
    await saveDb();
    return json(200, { token: user.token, user: { ...publicUser(user), followers: followerCount(user.id) } });
  }

  if (route === "/auth/login" && req.method === "POST") {
    const body = await readBody(req);
    const email = String(body.email || "").trim().toLowerCase();
    const password = String(body.password || "");
    const user = db.users.find((u) => u.email === email);
    if (!user || (await hashPassword(password, user.salt)) !== user.passwordHash) {
      return json(401, { message: "邮箱或密码不正确" });
    }
    if (user.banned) {
      return json(403, { code: "BANNED", message: "账号已被停用，如有疑问请联系站长" });
    }
    if (!user.token) user.token = uid().replace(/-/g, "");
    await saveDb();
    return json(200, { token: user.token, user: { ...publicUser(user), followers: followerCount(user.id) } });
  }

  // 站长重置会员密码：用户忘了密码就找站长，不用手动改数据文件。
  // 已登录用户自己改密码：要验旧密码，改完换一个 token（其它设备自动下线）
  if (route === "/auth/change-password" && req.method === "POST") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录已过期，先重新登录" });
    const body = await readBody(req);
    const oldPass = String(body.oldPassword || "");
    const newPass = String(body.newPassword || "");
    if (newPass.length < 6) return json(400, { message: "新密码至少 6 位" });
    if (oldPass === newPass) return json(400, { message: "新密码要和旧密码不一样" });
    const okOld = user.salt && user.passwordHash
      ? (await hashPassword(oldPass, user.salt)) === user.passwordHash
      : false;
    if (!okOld) return json(401, { message: "旧密码不对" });
    user.salt = [...crypto.getRandomValues(new Uint8Array(8))].map((b) => b.toString(16).padStart(2, "0")).join("");
    user.passwordHash = await hashPassword(newPass, user.salt);
    user.token = [...crypto.getRandomValues(new Uint8Array(24))].map((b) => b.toString(16).padStart(2, "0")).join("");
    await saveDb();
    return json(200, { ok: true, token: user.token, message: "密码已更新" });
  }

  if (route === "/auth/reset-password" && req.method === "POST") {
    const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (key !== SURVEY_KEY) return json(403, { message: "无权操作" });
    const body = await readBody(req);
    const email = String(body.email || "").trim().toLowerCase();
    const password = String(body.password || "");
    if (!email) return json(400, { message: "请填写邮箱" });
    if (password.length < 6) return json(400, { message: "新密码至少 6 位" });
    const user = db.users.find((u) => u.email === email);
    if (!user) return json(404, { message: "没有这个账号" });
    user.salt = [...crypto.getRandomValues(new Uint8Array(8))].map((b) => b.toString(16).padStart(2, "0")).join("");
    user.passwordHash = await hashPassword(password, user.salt);
    // 换密码后旧会话全部作废，避免别人拿旧 token 继续用
    user.token = [...crypto.getRandomValues(new Uint8Array(24))].map((b) => b.toString(16).padStart(2, "0")).join("");
    await saveDb();
    return json(200, { ok: true, email: user.email });
  }

  // ——— 账号云同步：积分/签到/收藏（换机、重装、清缓存后能还原） ———
  if (route === "/api/user/data" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录已过期" });
    return json(200, { data: user.data || null });
  }

  if (route === "/api/user/data" && req.method === "POST") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "请先登录" });
    const body = await readBody(req);
    const prev = user.data || {};
    const num = (v) => (Number.isFinite(Number(v)) ? Number(v) : 0);
    const points = Math.max(num(prev.points), num(body.points));
    const totalViews = Math.max(num(prev.totalViews), num(body.totalViews));
    const signDates = [...new Set([...(prev.signDates || []), ...(Array.isArray(body.signDates) ? body.signDates : [])].map(String))].slice(-400);
    const favoriteAlbums = [...new Set([...(prev.favoriteAlbums || []), ...(Array.isArray(body.favoriteAlbums) ? body.favoriteAlbums : [])].map(String))].slice(0, 200);
    const keyOf = (l) => `${l && l.time}|${l && l.reason}|${l && l.delta}`;
    const seen = new Set();
    const logs = [];
    for (const l of [...(Array.isArray(body.logs) ? body.logs : []), ...(prev.logs || [])]) {
      if (!l || typeof l !== "object") continue;
      const k = keyOf(l);
      if (seen.has(k)) continue;
      seen.add(k);
      logs.push({ reason: String(l.reason || ""), delta: num(l.delta), time: String(l.time || "") });
      if (logs.length >= 60) break;
    }
    const lastSignDate = String(body.lastSignDate || "") > String(prev.lastSignDate || "") ? String(body.lastSignDate || "") : String(prev.lastSignDate || "");
    user.data = { points, totalViews, signDates, favoriteAlbums, logs, lastSignDate, updatedAt: new Date().toISOString() };
    await saveDb();
    return json(200, { ok: true, data: user.data });
  }

  if (route === "/auth/me" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录已过期" });
    return json(200, { user: { ...publicUser(user), followers: followerCount(user.id) } });
  }

  // ——— 黄V资深创作者：粉丝满 200 可申请，站长审核 ———
  if (route === "/api/creator/me" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录已过期" });
    const followers = followerCount(user.id);
    return json(200, {
      followers,
      threshold: 200,
      status: user.creatorStatus || "none",
      canApply: followers >= 200 && user.creatorStatus !== "approved" && user.creatorStatus !== "pending",
      creator: user.creatorStatus === "approved",
      creatorSince: user.creatorSince || null,
    });
  }

  if (route === "/api/creator/apply" && req.method === "POST") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "请先登录" });
    const followers = followerCount(user.id);
    if (user.creatorStatus === "approved") {
      return json(400, { message: "你已经是资深创作者了" });
    }
    if (user.creatorStatus === "pending") {
      return json(400, { message: "申请已经提交，等站长审核就好" });
    }
    if (followers < 200) {
      return json(400, { message: `粉丝数还不够，还差 ${200 - followers} 个` });
    }
    user.creatorStatus = "pending";
    user.creatorAppliedAt = new Date().toISOString();
    await saveDb();
    return json(200, { ok: true, status: "pending", followers });
  }

  // 修改个人资料：昵称 / 简介 / 头像（头像只收 http 网络地址，本地路径不入库）
  if (route === "/auth/profile" && (req.method === "POST" || req.method === "PATCH")) {
    const body = await readBody(req);
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录已过期，先重新登录" });
    const nickname = String(body.nickname ?? "").trim();
    if (nickname.length) user.nickname = nickname;
    if (body.bio != null) user.bio = String(body.bio ?? "").trim();
    if (body.avatar != null) {
      const avatar = String(body.avatar ?? "").trim();
      if (avatar.startsWith("http")) user.avatar = avatar;
    }
    // 主页封面：只接受 http(s) 地址，传空串表示恢复默认渐变
    if (body.cover != null) {
      const cover = String(body.cover ?? "").trim();
      if (cover === "" || cover.startsWith("http")) user.cover = cover;
    }
    await saveDb();
    return json(200, { token: user.token, user: { ...publicUser(user), followers: followerCount(user.id) } });
  }

  if (route === "/auth/logout" && req.method === "POST") {
    const user = currentUser(req);
    if (user) {
      user.token = null;
      await saveDb();
    }
    return json(200, { ok: true });
  }

  // ——— 名额 ———
  if (route === "/api/invites/status" && req.method === "GET") {
    const stat = (g) => {
      const list = db.invites.filter((i) => i.group === g);
      const used = list.filter((i) => i.usedBy).length;
      return { total: list.length, used, left: list.length - used };
    };
    return json(200, { android: stat("android"), ios: stat("ios") });
  }

  // ——— 邀请码自助领取：替代人工一个个复制粘贴 ———
  // 同一名字重复来领，返回原来那个码（防丢）；按顺序从未领未用的码里取第一个。
  if (route === "/api/invite/claim" && req.method === "POST") {
    const body = await readBody(req);
    if (String(body.token || "").trim() !== CLAIM_TOKEN) {
      return json(403, { message: "领取口令不对，找站长要最新口令" });
    }
    const name = String(body.name || "").trim().replace(/\s+/g, " ").slice(0, 20);
    if (!name) return json(400, { message: "先填个称呼，方便站长对账" });
    const group = body.group === "ios" ? "ios" : "android";
    const same = (a, b) => String(a || "").trim().toLowerCase() === String(b || "").trim().toLowerCase();

    const pool = db.invites.filter((i) => i.group === group);
    const mine = pool.find((i) => i.assignedTo && same(i.assignedTo, name));
    if (mine) {
      return json(200, {
        ok: true, code: mine.code, group, reused: true,
        used: !!mine.usedBy,
        left: pool.filter((i) => !i.usedBy && !i.assignedTo).length,
      });
    }
    const free = pool.filter((i) => !i.usedBy && !i.assignedTo);
    if (!free.length) {
      return json(409, { message: "这个渠道的码已经发完了，等站长补货" });
    }
    const slot = free[0];
    slot.assignedTo = name;
    slot.assignedAt = new Date().toISOString();
    await saveDb();
    return json(200, {
      ok: true, code: slot.code, group, reused: false,
      left: free.length - 1,
    });
  }

  // ——— 故事（类似 Ins，24 小时后自动过期）———
  if (route === "/api/stories" && req.method === "GET") {
    const now = Date.now();
    const items = (db.stories || [])
      .filter((s) => new Date(s.expiresAt || 0).getTime() > now)
      .sort((a, b) => new Date(b.createdAt || 0) - new Date(a.createdAt || 0));
    return json(200, { items });
  }

  if (route === "/api/stories" && req.method === "POST") {
    const user = currentUser(req);
    if (!user) return json(401, { code: "NEED_LOGIN", message: "请先登录再发故事" });
    const blockedStory = bannedBlock(user);
    if (blockedStory) return blockedStory;

    const body = await readBody(req);
    const media = String(body.mediaUrl || "").trim();
    if (!/^https?:\/\//i.test(media) && !media.startsWith("assets/")) {
      return json(400, { code: "MEDIA_NOT_UPLOADED", message: "图片还没上传成功，请重试" });
    }

    const now = new Date();
    const story = {
      id: uid(),
      userId: user.id,
      userName: user.nickname || "Swiftie",
      avatar: user.avatar || "",
      mediaUrl: media,
      text: String(body.text || "").trim().slice(0, 200),
      createdAt: now.toISOString(),
      expiresAt: new Date(now.getTime() + 24 * 3600 * 1000).toISOString(),
    };

    db.stories = db.stories || [];
    db.stories.unshift(story);

    // 过期很久的顺手清掉，db.json 不要无限变大
    const cut = Date.now() - 7 * 24 * 3600 * 1000;
    db.stories = db.stories.filter((s) => new Date(s.createdAt || 0).getTime() > cut);

    await saveDb();
    return json(200, story);
  }

  // ——— 帖子 ———
  if (route === "/api/posts" && req.method === "GET") {
    const limit = Number(url.searchParams.get("limit") || 50);
    const viewer = currentUser(req);
    return json(200, {
      items: db.posts.slice(0, limit).map((p) => postFlags(p, viewer)),
    });
  }

  if (route === "/api/posts" && req.method === "POST") {
    // 必须登录：游客发的帖子图片只能存手机本地路径，换设备就整条裂掉。
    const user = currentUser(req);
    if (!user) return json(401, { code: "NEED_LOGIN", message: "请先登录再发帖" });
    const blocked = bannedBlock(user);
    if (blocked) return blocked;

    const body = await readBody(req);
    const author = authorOf(req);
    const content = String(body.content || "").trim();

    const images = [];
    const rawImages = Array.isArray(body.images) ? body.images : [];
    for (const item of rawImages) {
      const s = String(item || "").trim();
      if (!s) continue;
      // 只接受已经上传到服务端/内置资源的地址，手机本地路径一律拒收。
      if (!/^https?:\/\//i.test(s) && !s.startsWith("assets/")) {
        return json(400, {
          code: "IMAGE_NOT_UPLOADED",
          message: "有图片没有上传成功，请重试一次",
        });
      }
      images.push(s);
    }

    if (!content) return json(400, { code: "EMPTY", message: "正文不能为空" });
    const badWord = hitBanWord(content);
    if (badWord) return json(400, { code: "BANNED_WORD", message: "内容里含有不适合发布的内容，请修改后再发" });

    const layout = body.layout === "wide" || body.layout === "tall" ? body.layout : "auto";

    const post = {
      id: uid(),
      authorId: author.id,
      authorName: body.authorName || author.name,
      authorAvatar: body.authorAvatar || author.avatar,
      content,
      images,
      tag: body.tag || null,
      layout,
      time: "刚刚",
      likes: 0,
      comments: 0,
      bookmarks: 0,
      createdAt: new Date().toISOString(),
    };

    db.posts.unshift(post);
    await saveDb();
    return json(200, post);
  }

  {
    const m = route.match(/^\/api\/posts\/([^/]+)\/(like|bookmark)$/);
    if (m && req.method === "POST") {
      const [, postId, action] = m;
      const post = db.posts.find((p) => p.id === postId);
      if (!post) return json(404, { message: "帖子不存在" });
      // 必须登录：游客共用 "guest" 会把彼此的点赞互相抵消
      const user = currentUser(req);
      if (!user) return json(401, { code: "NEED_LOGIN", message: "先登录再点赞、收藏" });
      const map = action === "like" ? db.likes : db.bookmarks;
      const key = `${action}:${postId}`;
      const users = idList(map, key);
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      const on = idx < 0;
      // 计数永远等于真实用户数，不再自增自减
      if (action === "like") post.likes = users.length;
      else post.bookmarks = users.length;
      await saveDb();
      return json(200, action === "like"
        ? { liked: on, likes: users.length }
        : { bookmarked: on, bookmarks: users.length });
    }
  }

  // 删帖：站长密钥可删任意；普通登录用户只能删自己发的
  {
    const m = route.match(/^\/api\/posts\/([^/]+)\/delete$/);
    if (m && req.method === "POST") {
      const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
      const admin = key === SURVEY_KEY;
      const user = currentUser(req);
      const i = db.posts.findIndex((p) => p.id === m[1]);
      if (i < 0) return json(404, { message: "帖子不存在" });
      const target = db.posts[i];
      if (!admin && (!user || target.authorId !== user.id)) {
        return json(403, { message: "只能删除自己发布的帖子" });
      }
      const [gone] = db.posts.splice(i, 1);
      db.comments = (db.comments || []).filter((c) => c.postId !== gone.id);
      await saveDb();
      return json(200, { ok: true, id: gone.id });
    }
  }

  // ——— 评论 ———
  {
    const m = route.match(/^\/api\/posts\/([^/]+)\/comments$/);
    if (m && req.method === "GET") {
      const viewer = currentUser(req);
      const list = db.comments.filter((c) => c.postId === m[1]);
      return json(200, {
        items: list.map((c) => ({
          ...withRelTime(c),
          liked: viewer ? (db.likes[`clike:${c.id}`] || []).includes(viewer.id) : false,
        })),
        total: list.length,
      });
    }
    if (m && req.method === "POST") {
      const body = await readBody(req);
      const commenter = currentUser(req);
      const blockedComment = bannedBlock(commenter);
      if (blockedComment) return blockedComment;
      if (hitBanWord(body.content)) {
        return json(400, { code: "BANNED_WORD", message: "内容里含有不适合发布的内容，请修改后再发" });
      }
      const author = authorOf(req);
      const comment = {
        id: uid(),
        postId: m[1],
        authorId: author.id,
        authorName: body.authorName || author.name,
        content: String(body.content || ""),
        images: Array.isArray(body.images) ? body.images : [],
        parentId: body.parentId || null,
        replyTo: body.replyTo || null,
        time: "刚刚",
        likes: 0,
        createdAt: new Date().toISOString(),
      };
      if (!comment.content.trim()) return json(400, { message: "评论不能为空" });
      db.comments.unshift(comment);
      const post = db.posts.find((p) => p.id === m[1]);
      if (post) post.comments = (post.comments || 0) + 1;
      await saveDb();
      return json(200, comment);
    }
  }

  {
    const m = route.match(/^\/api\/comments\/([^/]+)\/like$/);
    if (m && req.method === "POST") {
      const comment = db.comments.find((c) => c.id === m[1]);
      if (!comment) return json(404, { message: "评论不存在" });
      const user = currentUser(req);
      if (!user) return json(401, { code: "NEED_LOGIN", message: "先登录再点赞评论" });
      const key = `clike:${m[1]}`;
      const users = idList(db.likes, key);
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      comment.likes = users.length;
      await saveDb();
      return json(200, { liked: idx < 0, likes: users.length });
    }
  }

  // ——— 视频 ———
  // —— 视频上传参数：只回上限，不下发任何令牌 ——
  if (route === "/api/video/upload-config" && req.method === "GET") {
    const viewer = currentUser(req);
    if (!viewer) return json(401, { message: "先登录再上传视频" });
    return json(200, { maxBytes: MAX_VIDEO_TOTAL, partSize: VIDEO_PART_SIZE });
  }

  if (route === "/api/videos" && req.method === "GET") {
    const limit = Number(url.searchParams.get("limit") || 200);
    const viewer = currentUser(req);
    const items = db.videos.slice(0, limit).map((v) => videoFlags(v, viewer));
    return json(200, { items });
  }

  // 播放计数：同一设备/IP 半小时内只算一次，刷新不刷量
  const viewMatch = route.match(/^\/api\/videos\/([^/]+)\/view$/);
  if (viewMatch && req.method === "POST") {
    const vid = decodeURIComponent(viewMatch[1]);
    const v = (db.videos || []).find((x) => x.id === vid);
    if (!v) return json(404, { message: "视频不存在" });
    const viewer = currentUser(req);
    const who = viewer ? viewer.id : clientIpOf(req);
    db.videoViews = db.videoViews || {};
    const seen = (db.videoViews[vid] = db.videoViews[vid] || {});
    const last = seen[who] || 0;
    if (Date.now() - last < 30 * 60 * 1000) {
      return json(200, { plays: v.plays || 0, counted: false });
    }
    seen[who] = Date.now();
    v.plays = (v.plays || 0) + 1;
    await saveDb();
    return json(200, { plays: v.plays, counted: true });
  }

  if (route === "/api/videos" && req.method === "POST") {
    const viewer = currentUser(req);
    if (!viewer) return json(401, { code: "NEED_LOGIN", message: "请先登录再发布视频" });
    const blockedVideo = bannedBlock(viewer);
    if (blockedVideo) return blockedVideo;

    const body = await readBody(req);
    const author = authorOf(req);

    const cover = String(body.coverAsset || "").trim();
    // 封面必须是服务端地址；手机本地路径换设备就打不开，直接拒收。
    if (cover && !/^https?:\/\//i.test(cover) && !cover.startsWith("assets/")) {
      return json(400, { code: "COVER_NOT_UPLOADED", message: "封面没有上传成功，请重试一次" });
    }
    const url = String(body.url || "").trim();
    if (!url) return json(400, { code: "NO_URL", message: "视频还没上传完，请稍后重试" });
    if (!/^https?:\/\//i.test(url)) {
      return json(400, { code: "BAD_URL", message: "视频地址无效，请重新上传" });
    }

    const ratio = ["9:16", "16:9", "1:1"].includes(body.ratio) ? body.ratio : "9:16";

    const video = {
      id: uid(),
      title: String(body.title || "").trim(),
      description: String(body.description || "").trim(),
      type: body.type || "mv",
      coverAsset: cover,
      url,
      duration: body.duration || "--:--",
      date: body.date || String(new Date().getFullYear()),
      source: body.source || "粉丝投稿",
      authorId: body.authorId || author.id,
      authorName: body.authorName || author.name,
      authorAvatar: body.authorAvatar || author.avatar,
      ratio,
      quality: body.quality || "1080p",
      speed: Number(body.speed || 1),
      watermarkText: body.watermarkText || "",
      watermarkPosition: body.watermarkPosition || "bottomLeft",
      watermarkOpacity: Number(body.watermarkOpacity || 0.65),
      watermarkSize: Number(body.watermarkSize || 14),
      subtitles: Array.isArray(body.subtitles) ? body.subtitles : [],
      likes: 0,
      plays: 0,
      commentCount: 0,
      createdAt: new Date().toISOString(),
    };
    if (!video.title) return json(400, { message: "请填写标题" });
    db.videos.unshift(video);
    db.follows
      .filter((f) => f.followingId === video.authorId)
      .forEach((f) =>
        pushNotification(f.followerId, "new_video", `${video.authorName} 发布了新视频：${video.title}`, {
          videoId: video.id,
        }),
      );
    await saveDb();
    return json(200, video);
  }

  // 本人删视频：登录态，只能删自己发的
  {
    const m = route.match(/^\/api\/videos\/([^/]+)\/delete$/);
    if (m && req.method === "POST") {
      const user = currentUser(req);
      if (!user) return json(401, { code: "NEED_LOGIN", message: "请先登录" });
      const i = db.videos.findIndex((v) => v.id === m[1]);
      if (i < 0) return json(404, { message: "视频不存在" });
      const target = db.videos[i];
      if (target.authorId !== user.id) {
        return json(403, { message: "只能删除自己发布的视频" });
      }
      const [gone] = db.videos.splice(i, 1);
      await saveDb();
      return json(200, { ok: true, id: gone.id });
    }
  }

  {
    const m = route.match(/^\/api\/videos\/([^/]+)\/(like|bookmark)$/);
    if (m && req.method === "POST") {
      const video = db.videos.find((v) => v.id === m[1]);
      if (!video) return json(404, { message: "视频不存在" });
      const user = currentUser(req);
      if (!user) return json(401, { code: "NEED_LOGIN", message: "先登录再点赞、收藏" });
      const isLike = m[2] === "like";
      const map = isLike ? db.likes : db.bookmarks;
      const key = `video:${m[1]}`;
      const users = idList(map, key);
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      const on = idx < 0;
      if (isLike) video.likes = users.length;
      else video.bookmarks = users.length;
      await saveDb();
      return json(200, isLike
        ? { liked: on, likes: users.length }
        : { bookmarked: on, bookmarks: users.length });
    }
  }

  // 视频评论：和帖子评论共用 db.comments，用 postId = "video:<id>" 归档
  {
    const m = route.match(/^\/api\/videos\/([^/]+)\/comments$/);
    if (m) {
      const video = db.videos.find((v) => v.id === m[1]);
      if (!video) return json(404, { message: "视频不存在" });
      const postId = `video:${m[1]}`;
      if (req.method === "GET") {
        const viewer = currentUser(req);
        const list = (db.comments || [])
          .filter((c) => c.postId === postId)
          .map((c) => ({
            ...withRelTime(c),
            liked: viewer ? (db.likes[`clike:${c.id}`] || []).includes(viewer.id) : false,
          }));
        return json(200, { items: list.slice(0, 100), total: list.length });
      }
      if (req.method === "POST") {
        const user = currentUser(req);
        if (!user) return json(401, { code: "NEED_LOGIN", message: "先登录再评论" });
        const blocked = bannedBlock(user);
        if (blocked) return blocked;
        const body = await readBody(req);
        const content = String(body.content || "").trim();
        if (!content) return json(400, { message: "评论不能为空" });
        if (hitBanWord(content)) {
          return json(400, { code: "BANNED_WORD", message: "内容里含有不适合发布的内容，请修改后再发" });
        }
        const comment = {
          id: uid(),
          postId,
          targetType: "video",
          videoId: m[1],
          authorId: user.id,
          authorName: body.authorName || user.nickname || "Swifties",
          content,
          images: Array.isArray(body.images) ? body.images : [],
          parentId: body.parentId || null,
          replyTo: body.replyTo || null,
          time: "刚刚",
          likes: 0,
          createdAt: new Date().toISOString(),
        };
        db.comments = db.comments || [];
        db.comments.unshift(comment);
        video.commentCount = videoComments(m[1]).length;
        await saveDb();
        return json(200, comment);
      }
    }
  }

  // ——— 关注 ———
  if (route === "/api/follows" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(200, { following: [], followers: [] });
    const following = db.follows
      .filter((f) => f.followerId === user.id)
      .map((f) => {
        const target = db.users.find((u) => u.id === f.followingId);
        return { authorId: f.followingId, authorName: (target && target.nickname) || f.followingName || "Swifties", time: f.time };
      });
    const followers = db.follows
      .filter((f) => f.followingId === user.id)
      .map((f) => {
        const src = db.users.find((u) => u.id === f.followerId);
        return { authorId: f.followerId, authorName: (src && src.nickname) || "Swifties", time: f.time };
      });
    return json(200, { following, followers });
  }

  if (route === "/api/follows" && req.method === "POST") {
    const body = await readBody(req);
    const user = currentUser(req) || { id: "guest", nickname: "Swifties" };
    let authorId = String(body.authorId || "");
    const authorName = String(body.authorName || "");
    // 没带 ID 时按昵称补查一次，保证库里存的是用户 uuid，跨帖子/视频能对上
    if (!authorId && authorName) {
      const target = db.users.find((u) => u.nickname === authorName);
      if (target) authorId = target.id;
    }
    const following = body.following !== false;
    const idx = db.follows.findIndex(
      (f) => f.followerId === user.id && (f.followingId === authorId || f.followingName === authorName),
    );
    if (!following) {
      if (idx >= 0) db.follows.splice(idx, 1);
      await saveDb();
      return json(200, { following: false });
    }
    if (idx < 0) {
      db.follows.push({ id: uid(), followerId: user.id, followingId: authorId, followingName: authorName, time: "刚刚" });
      pushNotification(authorId, "new_follower", `${user.nickname || "有人"} 关注了你`, { followerId: user.id });
      await saveDb();
    }
    return json(200, { following: true });
  }

  // ——— 找人：按 Swiftie 号 / 昵称 / 邮箱前缀搜人加好友 ———
  if (route === "/api/users/search" && req.method === "GET") {
    const me = currentUser(req);
    const q = String(url.searchParams.get("q") || "").trim().toLowerCase();
    if (!q) return json(200, { items: [] });
    const following = new Set(
      me ? db.follows.filter((f) => f.followerId === me.id).map((f) => f.followingId) : [],
    );
    const items = db.users
      .filter((u) => !u.banned)
      .filter((u) => u.id !== "guest")
      .filter((u) => {
        const nick = String(u.nickname || "").toLowerCase();
        const mail = String(u.email || "").toLowerCase();
        return sidOf(u).includes(q) || nick.includes(q) || mail.startsWith(q);
      })
      .slice(0, 20)
      .map((u) => ({
        id: u.id,
        sid: sidOf(u),
        nickname: u.nickname || "Swifties",
        bio: u.bio || "",
        avatar: u.avatar || "",
        creator: u.creatorStatus === "approved",
        followers: followerCount(u.id),
        following: following.has(u.id),
        isSelf: !!me && me.id === u.id,
      }));
    return json(200, { items });
  }

  // 看某个人主页（点头像/搜到人之后）
  if (route.startsWith("/api/users/") && req.method === "GET") {
    const id = decodeURIComponent(route.slice("/api/users/".length));
    const target = db.users.find((u) => u.id === id);
    if (!target) return json(404, { message: "没有找到这位 Swiftie" });
    const me = currentUser(req);
    return json(200, {
      user: {
        id: target.id,
        sid: sidOf(target),
        nickname: target.nickname || "Swifties",
        bio: target.bio || "",
        avatar: target.avatar || "",
        cover: target.cover || "",
        creator: target.creatorStatus === "approved",
        followers: followerCount(target.id),
        following: !!me && db.follows.some((f) => f.followerId === me.id && f.followingId === target.id),
        isSelf: !!me && me.id === target.id,
      },
    });
  }

  // ——— 私信：会话列表 ———
  if (route === "/api/dm/conversations" && req.method === "GET") {
    const me = currentUser(req);
    if (!me) return json(401, { message: "登录后才能聊天" });
    const all = db.dms.filter((m) => m.from === me.id || m.to === me.id);
    const map = new Map();
    for (const m of all) {
      const peerId = m.from === me.id ? m.to : m.from;
      const cur = map.get(peerId);
      if (!cur) {
        map.set(peerId, { peerId, last: m, unread: m.to === me.id && !m.read ? 1 : 0 });
      } else {
        if (new Date(m.createdAt).getTime() >= new Date(cur.last.createdAt).getTime()) cur.last = m;
        if (m.to === me.id && !m.read) cur.unread += 1;
      }
    }
    const items = [...map.values()]
      .sort((a, b) => new Date(b.last.createdAt) - new Date(a.last.createdAt))
      .map((c) => {
        const u = db.users.find((x) => x.id === c.peerId);
        return {
          peerId: c.peerId,
          peerSid: u ? sidOf(u) : "",
          peerName: (u && u.nickname) || "Swifties",
          peerAvatar: (u && u.avatar) || "",
          lastText: c.last.text,
          lastAt: c.last.createdAt,
          lastFromMe: c.last.from === me.id,
          unread: c.unread,
        };
      });
    return json(200, { items });
  }

  // ——— 私信：和某个人的消息记录 ———
  if (route === "/api/dm/messages" && req.method === "GET") {
    const me = currentUser(req);
    if (!me) return json(401, { message: "登录后才能聊天" });
    const peerId = String(url.searchParams.get("peer") || "");
    if (!peerId) return json(400, { message: "缺少聊天对象" });
    const limit = Math.min(Number(url.searchParams.get("limit") || 100), 200);
    const list = db.dms
      .filter(
        (m) =>
          (m.from === me.id && m.to === peerId) || (m.from === peerId && m.to === me.id),
      )
      .slice(-limit)
      .map((m) => ({ id: m.id, text: m.text, at: m.createdAt, mine: m.from === me.id }));
    // 顺手把对方发来的消息标记已读
    let dirty = false;
    for (const m of db.dms) {
      if (m.from === peerId && m.to === me.id && !m.read) {
        m.read = true;
        dirty = true;
      }
    }
    if (dirty) await saveDb();
    return json(200, { items: list });
  }

  // ——— 私信：发送 ———
  if (route === "/api/dm/messages" && req.method === "POST") {
    const me = currentUser(req);
    if (!me) return json(401, { message: "登录后才能聊天" });
    const blocked = bannedBlock(me);
    if (blocked) return blocked;
    const body = await readBody(req);
    const to = String(body.to || "");
    const text = String(body.text || "").trim();
    if (!text) return json(400, { message: "说点什么再发吧" });
    if (text.length > 1000) return json(400, { message: "一次最多 1000 字" });
    if (!to || to === me.id) return json(400, { message: "不能发给自己" });
    const target = db.users.find((u) => u.id === to);
    if (!target) return json(404, { message: "对方不在这个站里" });
    if (target.banned) return json(403, { message: "对方账号已停用" });
    if (hitBanWord(text)) return json(400, { code: "BAN_WORD", message: "这句话里有不合适的词，改一改吧" });

    const msg = {
      id: uid(),
      from: me.id,
      to,
      text,
      createdAt: new Date().toISOString(),
      read: false,
    };
    db.dms.push(msg);
    if (db.dms.length > 20000) db.dms.splice(0, db.dms.length - 20000);
    pushNotification(to, "dm", `${me.nickname || "有人"} 给你发了私信`, { from: me.id, text });
    await saveDb();
    return json(200, { item: { id: msg.id, text: msg.text, at: msg.createdAt, mine: true } });
  }

  // ——— 通知 ———
  if (route === "/api/notifications" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(200, { items: [] });
    return json(200, { items: db.notifications.filter((n) => n.userId === user.id) });
  }

  if (route === "/api/notifications/read" && req.method === "POST") {
    const user = currentUser(req);
    if (user) {
      db.notifications.filter((n) => n.userId === user.id).forEach((n) => (n.read = true));
      await saveDb();
    }
    return json(200, { ok: true });
  }

  // ——— 资讯 ———
  if (route === "/api/news" && req.method === "GET") {
    return json(200, { items: db.news.slice(0, Number(url.searchParams.get("limit") || 50)) });
  }

  // ——— 荣誉纪念日 / 音乐榜单 / 鸣谢 ———
  // 纪念日数据放在服务端，改日期或加内容不用重新发版。
  const HONOR_ALBUMS = [
    { id: "debut", title: "Taylor Swift", zh: "同名首专", date: "2006-10-24", kind: "original" },
    { id: "fearless", title: "Fearless", zh: "无畏", date: "2008-11-11", kind: "original" },
    { id: "speak-now", title: "Speak Now", zh: "爱的告白", date: "2010-10-25", kind: "original" },
    { id: "red", title: "Red", zh: "红", date: "2012-10-22", kind: "original" },
    { id: "1989", title: "1989", zh: "1989", date: "2014-10-27", kind: "original" },
    { id: "reputation", title: "reputation", zh: "声誉", date: "2017-11-10", kind: "original" },
    { id: "lover", title: "Lover", zh: "恋人", date: "2019-08-23", kind: "original" },
    { id: "folklore", title: "folklore", zh: "民间传说", date: "2020-07-24", kind: "original" },
    { id: "evermore", title: "evermore", zh: "永恒", date: "2020-12-11", kind: "original" },
    { id: "midnights", title: "Midnights", zh: "午夜", date: "2022-10-21", kind: "original" },
    { id: "ttpd", title: "The Tortured Poets Department", zh: "苦难诗人部", date: "2024-04-19", kind: "original" },
    { id: "showgirl", title: "The Life of a Showgirl", zh: "歌舞女郎的一生", date: "2025-10-03", kind: "original" },
    { id: "fearless-tv", title: "Fearless (Taylor's Version)", zh: "无畏（重录版）", date: "2021-04-09", kind: "taylorVersion" },
    { id: "red-tv", title: "Red (Taylor's Version)", zh: "红（重录版）", date: "2021-11-12", kind: "taylorVersion" },
    { id: "speak-now-tv", title: "Speak Now (Taylor's Version)", zh: "爱的告白（重录版）", date: "2023-07-07", kind: "taylorVersion" },
    { id: "1989-tv", title: "1989 (Taylor's Version)", zh: "1989（重录版）", date: "2023-10-27", kind: "taylorVersion" },
  ];
  const HONOR_DEBUT = { date: "2006-06-19", title: "出道日", note: "首支单曲 Tim McGraw 发行" };
  const HONOR_BIRTHDAY = { date: "1989-12-13", name: "Taylor Swift", nameZh: "泰勒·斯威夫特" };
  const HONOR_ACHIEVEMENTS = [
    { key: "grammy", label: "格莱美", value: "14 座", note: "63 次提名；年度专辑 4 次，史上唯一四封" },
    { key: "aoty", label: "年度专辑", value: "4 座", note: "Fearless / 1989 / folklore / Midnights" },
    { key: "ama", label: "全美音乐奖", value: "40 座", note: "史上获奖最多的艺人" },
    { key: "bbma", label: "公告牌音乐奖", value: "49 座", note: "史上获奖最多的艺人" },
    { key: "vma", label: "MTV 录影带大奖", value: "30 座", note: "年度录影带 5 次，史上最多" },
    { key: "ifpi", label: "IFPI 全球唱片艺人", value: "5 次", note: "年度全球唱片艺人获奖次数最多" },
    { key: "eras", label: "The Eras Tour", value: "149 场", note: "跨 5 大洲，票房约 20.8 亿美元，史上最高" },
    { key: "20y", label: "出道二十周年", value: "2006 – 2026", note: "从 Tim McGraw 到 The Life of a Showgirl" },
  ];
  const DEFAULT_SUPPORTERS = [
    { id: "taylorx", name: "TaylorX", role: "官方代购 · 拼团支持", note: "正版专辑拼团直邮，团长独立经营，长期补贴拼团运费", tier: "gold", createdAt: "2026-01-01T00:00:00.000Z" },
    { id: "all-swifties", name: "全体 Swifties", role: "内容 · 内测 · 反馈", note: "投稿、纠错、陪着这个站一点点长大的人", tier: "gold", createdAt: "2026-01-01T00:00:00.000Z" },
  ];

  // 服务器时间按北京时间算「今天」，避免跨时区把纪念日算错一天
  function honorToday() {
    const d = new Date(Date.now() + 8 * 3600 * 1000);
    return { y: d.getUTCFullYear(), m: d.getUTCMonth() + 1, day: d.getUTCDate() };
  }
  function honorDayNumber(y, m, d) {
    return Date.UTC(y, m - 1, d) / 86400000;
  }
  function honorDaysUntil(month, day) {
    const t = honorToday();
    const todayN = honorDayNumber(t.y, t.m, t.day);
    let n = honorDayNumber(t.y, month, day);
    if (n < todayN) n = honorDayNumber(t.y + 1, month, day);
    return Math.round(n - todayN);
  }
  function honorPayload() {
    const t = honorToday();
    const todayMD = `${String(t.m).padStart(2, "0")}-${String(t.day).padStart(2, "0")}`;
    const items = HONOR_ALBUMS.map((a) => {
      const [, m, d] = a.date.split("-").map(Number);
      const daysUntil = honorDaysUntil(m, d);
      return { ...a, month: m, day: d, daysUntil };
    });
    const debutMD = HONOR_DEBUT.date.slice(5);
    const birthdayMD = HONOR_BIRTHDAY.date.slice(5);
    const today = items.filter((a) => `${String(a.month).padStart(2, "0")}-${String(a.day).padStart(2, "0")}` === todayMD);
    if (todayMD === debutMD) today.push({ id: "debut-day", title: "出道日", zh: "Debut Day", date: HONOR_DEBUT.date, kind: "debut", daysUntil: 0, month: 6, day: 19 });
    if (todayMD === birthdayMD) today.push({ id: "birthday", title: "Taylor 生日", zh: "Birthday", date: HONOR_BIRTHDAY.date, kind: "birthday", daysUntil: 0, month: 12, day: 13 });
    // 「最近的纪念日」不设 45 天上限：专辑都集中在 4/7/8/10/11 月，
    // 12 月往往一个都不在窗口内，限死会得到空列表。
    const upcoming = items
      .filter((a) => a.daysUntil > 0)
      .sort((a, b) => a.daysUntil - b.daysUntil)
      .slice(0, 6);
    const birthdayDays = honorDaysUntil(12, 13);
    const birthdayYear = t.y + (birthdayDays === 0 ? 0 : 0) + (honorDayNumber(t.y, 12, 13) < honorDayNumber(t.y, t.m, t.day) ? 1 : 0);
    return {
      today: { date: `${t.y}-${todayMD}`, items: today },
      birthday: {
        date: HONOR_BIRTHDAY.date,
        daysUntil: birthdayDays,
        turningAge: birthdayYear - 1989,
        isToday: birthdayDays === 0,
      },
      debut: {
        date: HONOR_DEBUT.date,
        daysUntil: honorDaysUntil(6, 19),
        yearsSince: t.y - 2006,
      },
      upcoming,
      albums: items,
      achievements: HONOR_ACHIEVEMENTS,
      updatedAt: new Date().toISOString(),
    };
  }

  // 榜单：转发博物馆周榜，缓存 10 分钟，博物馆挂了就返回上次缓存
  let chartCache = { at: 0, payload: null, source: "museum.hiswifties.cn" };
  async function loadChart() {
    if (chartCache.payload && Date.now() - chartCache.at < 600000) return chartCache.payload;
    try {
      const res = await fetch("https://museum.hiswifties.cn/api/chart.json", { headers: { accept: "application/json" } });
      if (res.ok) {
        const data = await res.json();
        if (data && Array.isArray(data.entries) && data.entries.length) {
          chartCache = { at: Date.now(), payload: data, source: "museum.hiswifties.cn" };
          return data;
        }
      }
    } catch (e) {
      console.error("[chart] 拉取博物馆周榜失败", e && e.message);
    }
    if (chartCache.payload) return chartCache.payload;
    return null;
  }

  if (route === "/api/honors" && req.method === "GET") {
    return json(200, honorPayload());
  }

  if (route === "/api/chart" && req.method === "GET") {
    const data = await loadChart();
    if (!data) return json(502, { message: "榜单暂时拿不到，稍后再试" });
    return json(200, { ...data, proxiedAt: new Date().toISOString() });
  }

  if (route === "/api/supporters" && req.method === "GET") {
    if (!Array.isArray(db.supporters) || db.supporters.length === 0) {
      db.supporters = DEFAULT_SUPPORTERS.map((x) => ({ ...x }));
      await saveDb();
    }
    const list = db.supporters.filter((x) => !x.hidden).map((x) => ({
      id: x.id,
      name: x.name,
      role: x.role || "",
      note: x.note || "",
      tier: x.tier || "normal",
    }));
    return json(200, { items: list, updatedAt: new Date().toISOString() });
  }

  if (route === "/api/news" && req.method === "POST") {
    const body = await readBody(req);
    const item = Object.assign({ id: uid(), createdAt: new Date().toISOString() }, body);
    db.news.unshift(item);
    await saveDb();
    return json(200, item);
  }
  {
    const m = route.match(/^\/api\/news\/([^/]+)$/);
    if (m && req.method === "DELETE") {
      const i = db.news.findIndex((n) => n.id === m[1]);
      if (i >= 0) db.news.splice(i, 1);
      await saveDb();
      return json(200, { ok: true });
    }
  }

  // ——— Swifties Meet：线下活动发布 / 报名 / 审核 / 签到 ———
  // 发布权限：黄V认证团长，或站内第一位注册用户（站长），或带站长密钥的后台调用。
  const meetCode = () => {
    const ABC = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    let out = "";
    for (let i = 0; i < 8; i++) out += ABC[Math.floor(Math.random() * ABC.length)];
    return out;
  };
  const meetGet = (id) => db.events.find((e) => e.id === id) || null;
  const regsOf = (eventId) => db.eventRegs.filter((r) => r.eventId === eventId);
  const seatUsed = (eventId) =>
    regsOf(eventId).filter((r) => r.status === "approved" || r.status === "pending").length;
  function meetOwnerId() {
    const list = db.users.slice().sort((a, b) => String(a.createdAt || "").localeCompare(String(b.createdAt || "")));
    return list.length ? list[0].id : null;
  }
  function canPublishMeet(user) {
    if (!user) return false;
    if (user.banned) return false;
    return user.creatorStatus === "approved" || user.id === meetOwnerId();
  }
  function meetHost(e) {
    const u = db.users.find((x) => x.id === e.hostId);
    return {
      id: e.hostId,
      name: e.hostName || (u && u.nickname) || "Swifties",
      avatar: e.hostAvatar || (u && u.avatar) || "",
      verified: !!(u && u.creatorStatus === "approved"),
      official: !!e.official,
    };
  }
  function meetRegView(r) {
    const u = db.users.find((x) => x.id === r.userId);
    return {
      id: r.id,
      eventId: r.eventId,
      userId: r.userId,
      name: r.name,
      phone: r.phone,
      note: r.note || "",
      status: r.status,
      code: r.code,
      checkedInAt: r.checkedInAt || null,
      createdAt: r.createdAt,
      nickname: (u && u.nickname) || r.name,
      avatar: (u && u.avatar) || "",
    };
  }
  function meetEventView(e, viewer) {
    const used = seatUsed(e.id);
    const reg = viewer ? db.eventRegs.find((r) => r.eventId === e.id && r.userId === viewer.id && r.status !== "cancelled") : null;
    const mine = reg ? meetRegView(reg) : null;
    const isHost = !!viewer && (viewer.id === e.hostId || viewer.id === meetOwnerId());
    const start = Date.parse(e.startAt);
    return {
      id: e.id,
      title: e.title,
      subtitle: e.subtitle || "",
      cover: e.cover || "",
      city: e.city || "",
      venue: e.venue || "",
      address: e.address || "",
      startAt: e.startAt,
      endAt: e.endAt || "",
      capacity: e.capacity || 0,
      requireApproval: !!e.requireApproval,
      host: meetHost(e),
      desc: e.desc || "",
      notice: e.notice || "",
      status: e.status,
      createdAt: e.createdAt,
      approvedCount: regsOf(e.id).filter((r) => r.status === "approved").length,
      pendingCount: regsOf(e.id).filter((r) => r.status === "pending").length,
      seatsLeft: Math.max(0, (e.capacity || 0) - used),
      mine,
      isHost,
      ended: Number.isFinite(start) ? start < Date.now() : false,
    };
  }

  if (route === "/api/meet/me" && req.method === "GET") {
    const user = currentUser(req);
    return json(200, {
      canPublish: canPublishMeet(user),
      isCreator: !!(user && user.creatorStatus === "approved"),
      isOwner: !!(user && user.id === meetOwnerId()),
      upcoming: db.events.filter((e) => e.status === "published" && Date.parse(e.startAt) >= Date.now() - 6 * 3600 * 1000).length,
    });
  }

  if (route === "/api/meet/events" && req.method === "GET") {
    const viewer = currentUser(req);
    const filter = String(url.searchParams.get("filter") || "upcoming");
    const city = String(url.searchParams.get("city") || "").trim();
    const q = String(url.searchParams.get("q") || "").trim().toLowerCase();
    let list = db.events.filter((e) => e.status === "published");
    if (filter === "upcoming") list = list.filter((e) => Date.parse(e.startAt) >= Date.now() - 6 * 3600 * 1000);
    if (filter === "past") list = list.filter((e) => Date.parse(e.startAt) < Date.now() - 6 * 3600 * 1000);
    if (city) list = list.filter((e) => e.city === city);
    if (q) list = list.filter((e) => (e.title + " " + e.venue + " " + e.city + " " + (e.desc || "")).toLowerCase().includes(q));
    list.sort((a, b) => {
      const x = Date.parse(a.startAt), y = Date.parse(b.startAt);
      if (filter === "past") return y - x;
      return x - y;
    });
    const cities = [...new Set(db.events.filter((e) => e.status === "published").map((e) => e.city).filter(Boolean))].sort();
    return json(200, { events: list.slice(0, 100).map((e) => meetEventView(e, viewer)), cities });
  }

  if (route === "/api/meet/events" && req.method === "POST") {
    const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    const adminKey = key && key === SURVEY_KEY;
    const user = currentUser(req);
    if (!adminKey && !canPublishMeet(user)) {
      return json(403, { message: "线下活动目前只开放给官方和认证团长发布，先申请黄V认证吧" });
    }
    const body = await readBody(req);
    const title = String(body.title || "").trim();
    const city = String(body.city || "").trim();
    const venue = String(body.venue || "").trim();
    const startAt = String(body.startAt || "").trim();
    const capacity = Number.parseInt(body.capacity, 10);
    if (!title || title.length > 60) return json(400, { message: "活动名称必填，60 字以内" });
    if (!city || !venue) return json(400, { message: "城市和场地要填一下" });
    if (!Number.isFinite(Date.parse(startAt))) return json(400, { message: "开始时间格式不对" });
    if (!Number.isFinite(capacity) || capacity <= 0 || capacity > 500) return json(400, { message: "人数上限需在 1–500 之间" });
    const id = uid();
    const official = adminKey || (user && user.id === meetOwnerId());
    const e = {
      id,
      title,
      subtitle: String(body.subtitle || "").trim().slice(0, 80),
      cover: String(body.cover || "").trim().slice(0, 500),
      city,
      venue,
      address: String(body.address || "").trim().slice(0, 120),
      startAt: new Date(startAt).toISOString(),
      endAt: body.endAt && Number.isFinite(Date.parse(body.endAt)) ? new Date(body.endAt).toISOString() : "",
      capacity,
      requireApproval: body.requireApproval === true,
      hostId: user ? user.id : "official",
      hostName: (user && user.nickname) || "Hi, Swifties 官方",
      hostAvatar: (user && user.avatar) || "",
      official: official,
      desc: String(body.desc || "").trim().slice(0, 4000),
      notice: String(body.notice || "").trim().slice(0, 1000),
      status: body.draft === true ? "draft" : "published",
      createdAt: new Date().toISOString(),
    };
    db.events.unshift(e);
    await saveDb();
    return json(200, { event: meetEventView(e, user) });
  }

  if (route.startsWith("/api/meet/events/") && req.method === "GET") {
    const rest = route.slice("/api/meet/events/".length);
    if (rest.endsWith("/registrations")) {
      const eventId = rest.slice(0, -"/registrations".length);
      const e = meetGet(eventId);
      if (!e) return json(404, { message: "活动不存在" });
      const user = currentUser(req);
      const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
      const allowed = user && (user.id === e.hostId || user.id === meetOwnerId());
      if (!allowed && key !== SURVEY_KEY) return json(403, { message: "只有主办方可以查看报名名单" });
      const list = regsOf(e.id)
        .filter((r) => r.status !== "cancelled")
        .sort((a, b) => String(a.createdAt).localeCompare(String(b.createdAt)));
      return json(200, {
        event: meetEventView(e, user),
        registrations: list.map(meetRegView),
        checkedIn: list.filter((r) => r.checkedInAt).length,
      });
    }
    const e = meetGet(rest);
    if (!e) return json(404, { message: "活动不存在" });
    return json(200, { event: meetEventView(e, currentUser(req)) });
  }

  if (route.startsWith("/api/meet/events/") && req.method === "PATCH") {
    const id = route.slice("/api/meet/events/".length).split("/")[0];
    const e = meetGet(id);
    if (!e) return json(404, { message: "活动不存在" });
    const user = currentUser(req);
    const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (!(user && (user.id === e.hostId || user.id === meetOwnerId())) && key !== SURVEY_KEY) {
      return json(403, { message: "只有主办方可以修改活动" });
    }
    const body = await readBody(req);
    if (body.status && ["published", "cancelled", "finished", "draft"].includes(body.status)) {
      if (body.status === "published" && Date.parse(e.startAt) < Date.now()) {
        return json(400, { message: "活动时间已经过了，改不回上架状态" });
      }
      e.status = body.status;
    }
    const textFields = [["title", 60], ["subtitle", 80], ["city", 20], ["venue", 60], ["address", 120], ["desc", 4000], ["notice", 1000], ["cover", 500]];
    for (const [k, max] of textFields) {
      if (body[k] !== undefined) e[k] = String(body[k] || "").trim().slice(0, max);
    }
    if (body.startAt && Number.isFinite(Date.parse(body.startAt))) e.startAt = new Date(body.startAt).toISOString();
    if (body.capacity !== undefined) {
      const c = Number.parseInt(body.capacity, 10);
      if (!Number.isFinite(c) || c <= 0 || c > 500) return json(400, { message: "人数上限需在 1–500 之间" });
      if (c < seatUsed(e.id)) return json(400, { message: "已有 " + seatUsed(e.id) + " 人占位，上限不能小于这个数" });
      e.capacity = c;
    }
    if (body.requireApproval !== undefined) e.requireApproval = body.requireApproval === true;
    e.updatedAt = new Date().toISOString();
    await saveDb();
    return json(200, { event: meetEventView(e, user) });
  }

  if (route.startsWith("/api/meet/events/") && route.endsWith("/register") && req.method === "POST") {
    const e = meetGet(route.slice("/api/meet/events/".length).slice(0, -"/register".length));
    if (!e) return json(404, { message: "活动不存在" });
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录后才能报名" });
    if (bannedBlock(user)) return bannedBlock(user);
    if (e.status !== "published") return json(400, { message: "活动已下架或已结束" });
    if (Date.parse(e.startAt) < Date.now()) return json(400, { message: "活动已经开始，报名已截止" });
    const body = await readBody(req);
    const name = String(body.name || user.nickname || "").trim().slice(0, 24);
    const phone = String(body.phone || "").trim();
    if (!name) return json(400, { message: "填一下怎么称呼你" });
    if (phone && !/^[0-9+\-\s]{6,20}$/.test(phone)) return json(400, { message: "手机号格式不太对" });
    const dup = db.eventRegs.find((r) => r.eventId === e.id && r.userId === user.id && r.status !== "cancelled");
    if (dup) return json(409, { message: dup.status === "pending" ? "报名已提交，等主办方审核" : "你已经报名这个活动了" });
    if (seatUsed(e.id) >= e.capacity) return json(409, { message: "名额已满，下次早点来" });
    const reg = {
      id: uid(),
      eventId: e.id,
      userId: user.id,
      name,
      phone,
      note: String(body.note || "").trim().slice(0, 200),
      status: e.requireApproval ? "pending" : "approved",
      code: meetCode(),
      checkedInAt: null,
      createdAt: new Date().toISOString(),
    };
    db.eventRegs.push(reg);
    if (e.hostId && e.hostId !== user.id) {
      pushNotification(e.hostId, "meet", name + " 报名了「" + e.title + "」", { eventId: e.id, regId: reg.id });
    }
    await saveDb();
    return json(200, { registration: meetRegView(reg), event: meetEventView(e, user) });
  }

  if (route.startsWith("/api/meet/events/") && route.endsWith("/cancel-registration") && req.method === "POST") {
    const e = meetGet(route.slice("/api/meet/events/".length).slice(0, -"/cancel-registration".length));
    if (!e) return json(404, { message: "活动不存在" });
    const user = currentUser(req);
    if (!user) return json(401, { message: "请先登录" });
    const reg = db.eventRegs.find((r) => r.eventId === e.id && r.userId === user.id && r.status !== "cancelled");
    if (!reg) return json(404, { message: "没有找到你的报名" });
    if (reg.checkedInAt) return json(400, { message: "已签到，不能取消了" });
    reg.status = "cancelled";
    reg.updatedAt = new Date().toISOString();
    await saveDb();
    return json(200, { ok: true });
  }

  if (route.startsWith("/api/meet/events/") && route.includes("/registrations/") && req.method === "POST") {
    const parts = route.split("/");
    const eventId = parts[4], regId = parts[6];
    const e = meetGet(eventId);
    if (!e) return json(404, { message: "活动不存在" });
    const user = currentUser(req);
    const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (!(user && (user.id === e.hostId || user.id === meetOwnerId())) && key !== SURVEY_KEY) {
      return json(403, { message: "只有主办方可以审核报名" });
    }
    const reg = db.eventRegs.find((r) => r.id === regId && r.eventId === e.id);
    if (!reg) return json(404, { message: "报名记录不存在" });
    const body = await readBody(req);
    if (body.action === "reject") {
      reg.status = "rejected";
    } else if (body.action === "approve") {
      if (reg.status === "approved") return json(200, { ok: true });
      // 待审报名已经占了名额，这里只需确认已通过人数没超过上限，不能再按 seatUsed 判断，否则满员时最后一位永远审不过。
      const approvedNow = regsOf(e.id).filter((r) => r.status === "approved").length;
      if (approvedNow >= e.capacity) return json(409, { message: "名额已满，先拒绝或扩一下上限" });
      reg.status = "approved";
      pushNotification(reg.userId, "meet", "你报名的「" + e.title + "」已通过", { eventId: e.id, regId: reg.id });
    } else {
      return json(400, { message: "action 只能是 approve / reject" });
    }
    reg.updatedAt = new Date().toISOString();
    await saveDb();
    return json(200, { ok: true, registration: meetRegView(reg) });
  }

  if (route.startsWith("/api/meet/events/") && route.endsWith("/checkin") && req.method === "POST") {
    const e = meetGet(route.slice("/api/meet/events/".length).slice(0, -"/checkin".length));
    if (!e) return json(404, { message: "活动不存在" });
    const user = currentUser(req);
    const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (!(user && (user.id === e.hostId || user.id === meetOwnerId())) && key !== SURVEY_KEY) {
      return json(403, { message: "只有主办方可以核销签到" });
    }
    const body = await readBody(req);
    const raw = String(body.code || "").trim().toUpperCase().replace(/^SWM:/, "");
    if (!raw) return json(400, { message: "没有识别到签到码" });
    const reg = db.eventRegs.find((r) => r.eventId === e.id && r.code === raw && r.status !== "cancelled");
    if (!reg) return json(404, { message: "这个码不属于本活动，或报名已取消" });
    if (reg.status === "pending") return json(400, { message: "这位还在待审核，先去名单里通过" });
    if (reg.checkedInAt) return json(409, { message: reg.name + " 已经签到过了", registration: meetRegView(reg) });
    reg.checkedInAt = new Date().toISOString();
    reg.updatedAt = reg.checkedInAt;
    await saveDb();
    return json(200, { ok: true, registration: meetRegView(reg) });
  }

  if (route === "/api/meet/mine" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "请先登录" });
    const list = db.eventRegs
      .filter((r) => r.userId === user.id && r.status !== "cancelled")
      .sort((a, b) => String(b.createdAt).localeCompare(String(a.createdAt)))
      .map((r) => {
        const e = meetGet(r.eventId);
        return e ? { registration: meetRegView(r), event: meetEventView(e, user) } : null;
      })
      .filter(Boolean);
    return json(200, { items: list });
  }

  if (route === "/api/meet/hosting" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "请先登录" });
    const list = db.events
      .filter((e) => e.hostId === user.id || user.id === meetOwnerId())
      .sort((a, b) => Date.parse(b.startAt) - Date.parse(a.startAt))
      .map((e) => meetEventView(e, user));
    return json(200, { events: list });
  }

  // ——— App 版本：客户端启动时来问一次，有新包就给下载地址 ———
  // ——— IP 属地：App 个人主页显示「IP 属地 重庆」———
  // 用请求头的真实 IP 反查，服务端查一次缓存 10 分钟，避免每次打开都打第三方接口。
  if (route === "/api/ip" && req.method === "GET") {
    const ip = clientIpOf(req);
    if (!ip) return json(200, { ip: "", province: "", city: "", isp: "" });
    const hit = ipLocateCache.get(ip);
    if (hit && Date.now() - hit.at < 10 * 60 * 1000) return json(200, hit.data);
    const data = { ip, province: "", city: "", isp: "" };
    try {
      const r = await fetch(
        `http://ip-api.com/json/${encodeURIComponent(ip)}?lang=zh-CN&fields=status,regionName,city,isp`,
        { signal: AbortSignal.timeout(4000) },
      );
      const j = await r.json();
      if (j && j.status === "success") {
        data.province = String(j.regionName || "").trim().slice(0, 20);
        data.city = String(j.city || "").trim().slice(0, 20);
        data.isp = String(j.isp || "").trim().slice(0, 30);
      }
    } catch (e) {
      console.error("[ip] 查询失败", e && e.message);
    }
    ipLocateCache.set(ip, { at: Date.now(), data });
    return json(200, data);
  }

  if (route === "/api/app/version" && req.method === "GET") {
    const raw = await storage.get("app/release");
    if (!raw) return json(200, { latest: null });
    let rel = null;
    try {
      rel = JSON.parse(typeof raw === "string" ? raw : new TextDecoder().decode(raw));
    } catch {
      rel = null;
    }
    return json(200, { latest: rel });
  }

  // 发布新版本（站长专用）：只存元信息，安装包本身放对象存储/CDN，避免仓库被二进制撑大
  if (route === "/api/app/release" && req.method === "POST") {
    const key = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (key !== SURVEY_KEY) return json(403, { message: "无权操作" });
    const body = await readBody(req);
    const version = String(body.version || "").trim().slice(0, 20);
    const link = String(body.url || "").trim();
    const build = Number.parseInt(body.build, 10);
    if (!version) return json(400, { message: "版本号必填" });
    if (!Number.isFinite(build) || build <= 0) return json(400, { message: "版本序号必须是正整数" });
    if (!/^https?:\/\//.test(link)) return json(400, { message: "安装包链接必须是 http(s) 直链" });
    const size = Number.isFinite(Number(body.size)) ? Math.max(0, Number(body.size)) : 0;
    const notes = Array.isArray(body.notes)
      ? body.notes.map((n) => String(n).trim()).filter(Boolean).slice(0, 12)
      : [];
    const rel = {
      version,
      build,
      url: link.slice(0, 500),
      size,
      sha256: String(body.sha256 || "").slice(0, 128),
      force: Boolean(body.force),
      notes,
      publishedAt: new Date().toISOString(),
    };
    await storage.set("app/release", JSON.stringify(rel));
    return json(200, { ok: true, latest: rel });
  }

  // ——— 视频直传：小片段存单文件，长视频按 8MB 分片存 ———
  if (route === "/api/video/upload" && req.method === "POST") {
    const viewer = currentUser(req);
    if (!viewer) return json(401, { message: "先登录再上传视频" });
    const ct = String(req.headers.get("content-type") || "").toLowerCase();
    let bytes;
    try {
      bytes = new Uint8Array(await req.arrayBuffer());
    } catch {
      return json(400, { message: "没收到视频内容" });
    }
    if (!bytes.length) return json(400, { message: "没收到视频内容" });
    if (bytes.length > MAX_VIDEO_TOTAL) {
      return json(413, {
        message: "这条视频超过 60MB，用剪映压到 720p 或剪短一点再传",
        tooLarge: true,
        maxBytes: MAX_VIDEO_TOTAL,
      });
    }
    const ext = ct.includes("webm") ? "webm" : ct.includes("quicktime") ? "mov" : "mp4";
    const id = uid();

    if (bytes.length <= MAX_VIDEO_UPLOAD && ext !== "mov") {
      // 小视频也走 videos/<id>/ 这套：统一进转码队列，编码和 moov 位置都能规整
      dropBlob(`videos/${id}/part-0`);
      await storage.set(`videos/${id}/part-0`, bytesToBase64(bytes));
      await storage.set(
        `videos/${id}/meta`,
        JSON.stringify({ size: bytes.length, parts: 1, mime: `video/${ext}`, ext }),
      );
      queueTranscode(id, bytes.length);
      return json(200, {
        url: `/v/${id}.${ext === "webm" ? "webm" : "mp4"}`,
        size: bytes.length,
        channel: "inline",
        processing: true,
      });
    }
    if (bytes.length <= MAX_VIDEO_UPLOAD && ext === "mov") {
      // 小段 .mov 也走分片目录 + 后台转码，保证安卓端能播
      dropBlob(`videos/${id}/part-0`);
      await storage.set(`videos/${id}/part-0`, bytesToBase64(bytes));
      await storage.set(
        `videos/${id}/meta`,
        JSON.stringify({ size: bytes.length, parts: 1, mime: "video/quicktime", ext: "mov" }),
      );
      await queueTranscode(id, bytes.length);
      return json(200, { url: `/v/${id}.mp4`, size: bytes.length, channel: "chunked" });
    }

    // 长视频：切成 8MB 一片，每片单独写，避免单次请求体过大
    const parts = Math.ceil(bytes.length / VIDEO_PART_SIZE);
    for (let i = 0; i < parts; i++) {
      const slice = bytes.subarray(i * VIDEO_PART_SIZE, Math.min((i + 1) * VIDEO_PART_SIZE, bytes.length));
      dropBlob(`videos/${id}/part-${i}`);
      await storage.set(`videos/${id}/part-${i}`, bytesToBase64(slice));
    }
    await storage.set(`videos/${id}/meta`, JSON.stringify({ size: bytes.length, parts, mime: `video/${ext === "mov" ? "quicktime" : ext}`, ext }));
    queueTranscode(id, bytes.length);
    return json(200, {
      url: `/v/${id}.${ext === "webm" ? "webm" : "mp4"}`,
      size: bytes.length,
      channel: "chunked",
    });
  }

  // ——— 视频分片直传：网页端（尤其 iOS Safari）按 8MB 一片往上送 ———
  // 手机上一次把 60MB 塞进一个请求最容易断，断了要从头来；
  // 分成若干片，每片独立成败，进度也真实。老客户端仍可用上面的整段接口。
  if (route === "/api/video/upload/init" && req.method === "POST") {
    const viewer = currentUser(req);
    if (!viewer) return json(401, { message: "先登录再上传视频" });
    const body = await readBody(req);
    const size = Number(body.size || 0);
    if (!size) return json(400, { message: "没收到视频大小" });
    if (size > MAX_VIDEO_TOTAL) {
      return json(413, {
        message: "这条视频超过 60MB，用剪映压到 720p 或剪短一点再传",
        tooLarge: true,
        maxBytes: MAX_VIDEO_TOTAL,
      });
    }
    const partSize = VIDEO_PART_SIZE;
    const parts = Math.ceil(size / partSize);
    if (parts > 64) return json(400, { message: "分片太多，换个更短的视频" });
    const uploadId = uid();
    return json(200, { uploadId, partSize, parts, maxBytes: MAX_VIDEO_TOTAL });
  }

  if (route === "/api/video/upload/part" && req.method === "POST") {
    const viewer = currentUser(req);
    if (!viewer) return json(401, { message: "先登录再上传视频" });
    const q = new URL(req.url, "http://localhost").searchParams;
    const u = String(q.get("u") || "");
    const idx = Number(q.get("i"));
    if (!/^[0-9a-f-]{20,40}$/i.test(u)) return json(400, { message: "上传编号不对" });
    if (!Number.isInteger(idx) || idx < 0 || idx > 63) return json(400, { message: "分片序号不对" });
    let bytes;
    try {
      bytes = new Uint8Array(await req.arrayBuffer());
    } catch {
      return json(400, { message: "没收完这一段，重传这片" });
    }
    if (!bytes.length) return json(400, { message: "这片是空的，重传这片" });
    if (bytes.length > VIDEO_PART_SIZE) return json(413, { message: "单片超过 8MB，分小一点" });
    dropBlob(`videos/${u}/part-${idx}`);
    await storage.set(`videos/${u}/part-${idx}`, bytesToBase64(bytes));
    return json(200, { ok: true, index: idx, size: bytes.length });
  }

  if (route === "/api/video/upload/finish" && req.method === "POST") {
    const viewer = currentUser(req);
    if (!viewer) return json(401, { message: "先登录再上传视频" });
    const body = await readBody(req);
    const u = String(body.u || "");
    const size = Number(body.size || 0);
    const mime = String(body.mime || "video/mp4").toLowerCase();
    if (!/^[0-9a-f-]{20,40}$/i.test(u)) return json(400, { message: "上传编号不对" });
    if (!size) return json(400, { message: "缺少视频大小" });
    const partSize = VIDEO_PART_SIZE;
    const parts = Math.ceil(size / partSize);
    // 抽查首片和末片真正落盘了，避免拼出半截视频
    const first = await loadBlob(storage, `videos/${u}/part-0`);
    const last = await loadBlob(storage, `videos/${u}/part-${parts - 1}`);
    if (!first || !last) return json(400, { message: "分片不全，重新上传这条视频" });
    const ext = mime.includes("webm") ? "webm" : mime.includes("quicktime") ? "mov" : "mp4";
    await storage.set(
      `videos/${u}/meta`,
      JSON.stringify({ size, parts, mime: `video/${ext === "mov" ? "quicktime" : ext}`, ext }),
    );
    queueTranscode(u, size);
    // 统一给 .mp4 结尾的地址；转码后大小以 meta 为准
    const finalMeta = await storage.get(`videos/${u}/meta`);
    let finalSize = size;
    if (finalMeta) {
      try { finalSize = JSON.parse(finalMeta).size || size; } catch (e) {}
    }
    return json(200, {
      url: `/v/${u}.${ext === "webm" ? "webm" : "mp4"}`,
      size: finalSize,
      parts,
      channel: "chunked-direct",
    });
  }

  // ——— 视频封面：/v/<id>.jpg 首帧截图，列表页先显示它，点开再加载视频 ———
  {
    const m = route.match(/^\/v\/([^/]+)\.jpg$/);
    if (m && (req.method === "GET" || req.method === "HEAD")) {
      const id = m[1];
      const fsp = await import("node:fs/promises");
      const os = await import("node:os");
      const nodePath = await import("node:path");
      const { execFile } = await import("node:child_process");
      const dir = nodePath.join(process.env.DATA_DIR || "/opt/hi-swifties/data", "posters");
      const outFile = nodePath.join(dir, `${id.replace(/[^A-Za-z0-9_-]/g, "")}.jpg`);
      const headers = { ...CORS, "Content-Type": "image/jpeg", "Cache-Control": "public, max-age=2592000, immutable" };
      let buf = null;
      try {
        buf = await fsp.readFile(outFile);
      } catch (e) {
        if (e && e.code !== "ENOENT") console.error("[poster] 读缓存失败", e.message);
      }
      if (!buf) {
        const rawMeta = await storage.get(`videos/${id}/meta`);
        if (!rawMeta) return json(404, { message: "视频不存在" });
        let meta;
        try { meta = JSON.parse(typeof rawMeta === "string" ? rawMeta : new TextDecoder().decode(rawMeta)); } catch { return json(404, { message: "视频索引损坏" }); }
        const parts = Number(meta.parts || 0);
        const chunks = [];
        for (let i = 0; i < parts; i++) {
          const b = await loadBlob(storage, `videos/${id}/part-${i}`);
          if (!b) break;
          chunks.push(b);
        }
        if (!chunks.length) return json(404, { message: "视频分片缺失" });
        await fsp.mkdir(dir, { recursive: true });
        const tmpIn = nodePath.join(os.tmpdir(), `hs-poster-${Date.now()}.src`);
        await fsp.writeFile(tmpIn, Buffer.concat(chunks));
        try {
          await new Promise((resolve, reject) => {
            execFile("ffmpeg", ["-y", "-ss", "0.5", "-i", tmpIn, "-frames:v", "1", "-vf", "scale='min(960,iw)':-2", "-q:v", "4", outFile],
              { timeout: 40000, maxBuffer: 2 * 1024 * 1024 }, (err) => (err ? reject(err) : resolve()));
          });
          buf = await fsp.readFile(outFile);
        } catch (e) {
          console.error("[poster] 生成失败", id, e && e.message);
          return json(404, { message: "封面生成失败" });
        } finally {
          await fsp.rm(tmpIn, { force: true });
        }
      }
      if (!buf || !buf.length) return json(404, { message: "封面为空" });
      headers["Content-Length"] = String(buf.length);
      if (req.method === "HEAD") return new Response(null, { status: 200, headers });
      return new Response(buf, { status: 200, headers });
    }
  }

  // ——— 视频直链：支持 Range，并且是边读边发（不再攒满整个文件才吐字节）———
  {
    const m = route.match(/^\/v\/([^/]+)\.(mp4|webm|mov|apk)$/);
    if (m && (req.method === "GET" || req.method === "HEAD")) {
      const id = m[1];
      const rawMeta = await storage.get(`videos/${id}/meta`);
      if (!rawMeta) return json(404, { message: "视频不存在" });
      let meta;
      try {
        meta = JSON.parse(typeof rawMeta === "string" ? rawMeta : new TextDecoder().decode(rawMeta));
      } catch {
        return json(500, { message: "视频索引损坏" });
      }
      const size = Number(meta.size || 0);
      const partCount = Number(meta.parts || 0);
      const type = meta.mime || "video/mp4";
      const headers = {
        ...CORS,
        "Content-Type": type,
        "Accept-Ranges": "bytes",
        // 正在转码的 .mov 不要被缓存：转完同一个链接内容会变，缓存住了就是黑屏
        "Cache-Control": type.includes("android.package-archive")
          ? "public, max-age=600"
          : meta.transcoded
            ? "public, max-age=86400"
            : "no-cache, must-revalidate",
      };
      if (type.includes("android.package-archive")) {
        headers["Content-Disposition"] = `attachment; filename="${meta.fileName || "Hi-Swifties.apk"}"`;
      }

      const { start, end, status } = parseRange(req.headers.get("range"), size);
      if (status === 416) {
        return new Response(null, { status: 416, headers: { ...headers, "Content-Range": `bytes */${size}` } });
      }
      if (status === 206) headers["Content-Range"] = `bytes ${start}-${end}/${size}`;
      headers["Content-Length"] = String(end - start + 1);
      if (req.method === "HEAD") return new Response(null, { status, headers });

      const first = Math.floor(start / VIDEO_PART_SIZE);
      const last = Math.min(Math.floor(end / VIDEO_PART_SIZE), partCount - 1);
      let cursor = first;
      const stream = new ReadableStream({
        async pull(controller) {
          while (cursor <= last) {
            const part = cursor++;
            const buf = await loadBlob(storage, `videos/${id}/part-${part}`);
            if (!buf) continue;
            const partStart = part * VIDEO_PART_SIZE;
            const from = Math.max(0, start - partStart);
            const to = Math.min(buf.length, end - partStart + 1);
            if (to > from) {
              controller.enqueue(buf.subarray(from, to));
              return;
            }
          }
          controller.close();
        },
      });
      return new Response(stream, { status, headers });
    }
  }

  // ——— 上传：multipart 直传，省掉 base64 的 25% 膨胀 ———
  // 客户端优先走这个接口；老版本 App 仍打 /api/upload，两条都保留。
  if (route === "/api/upload/file" && req.method === "POST") {
    let file = null;
    try {
      const form = await req.formData();
      file = form.get("file");
    } catch {
      return json(400, { message: "表单解析失败" });
    }
    if (!file || typeof file === "string" || typeof file.arrayBuffer !== "function") {
      return json(400, { message: "没有拿到文件" });
    }
    const raw = new Uint8Array(await file.arrayBuffer());
    if (raw.length === 0) return json(400, { message: "文件是空的" });
    if (raw.length > MAX_IMAGE_UPLOAD) return json(413, { message: "图片太大，单张请控制在 12MB 以内" });

    let norm;
    try {
      norm = await normalizeImageBytes(raw);
    } catch (e) {
      if (e && e.code === "HEIC_UNSUPPORTED") {
        return json(415, { message: "这张 HEIC 照片转码失败，请在相册里导出成 JPG 再传" });
      }
      if (e && e.code === "NOT_IMAGE") return json(400, { message: "这不是图片文件" });
      return json(500, { message: "图片处理失败，换一张试试" });
    }
    const bytes = norm.bytes;
    const mime = norm.mime;
    const ext = norm.ext;
    const fileName = `${uid()}.${ext}`;
    const b64 = bytesToBase64(bytes);
    if (bytes.length <= IMG_INLINE_MAX) {
      await storage.set(`uploads/${fileName}`, b64);
      primeThumbs(storage, fileName);
      return json(200, { url: "/uploads/" + fileName, mime, size: bytes.length, normalized: norm.changed, channel: "multipart" });
    }
    const parts = Math.ceil(bytes.length / IMG_INLINE_MAX);
    for (let i = 0; i < parts; i++) {
      const slice = bytes.slice(i * IMG_INLINE_MAX, Math.min((i + 1) * IMG_INLINE_MAX, bytes.length));
      dropBlob(`uploads/${fileName}/part-${i}`);
      await storage.set(`uploads/${fileName}/part-${i}`, bytesToBase64(slice));
    }
    await storage.set(`uploads/${fileName}/meta`, JSON.stringify({ size: bytes.length, parts, mime, ext }));
    primeThumbs(storage, fileName);
    return json(200, { url: "/uploads/" + fileName, mime, size: bytes.length, normalized: norm.changed, channel: "multipart-chunked" });
  }

  // ——— 上传（Blob 存 base64，单文件 5MB 上限）———
  // GitHub contents API 单文件只能写到 1MB 左右，超过就写不进去，头像/配图会变成 404。
  // 所以大于 IMG_INLINE_MAX 的文件切片存，GET 时再拼回一整块，客户端用的 URL 完全不变。
  if (route === "/api/upload" && req.method === "POST") {
    const body = await readBody(req);
    const match = String(body.dataUrl || "").match(/^data:([^;]+);base64,(.*)$/);
    if (!match) return json(400, { message: "文件格式不正确" });
    const mime = match[1];
    const b64 = match[2];
    if (b64.length * 0.75 > MAX_UPLOAD) return json(400, { message: "文件太大，请控制在 5MB 以内" });
    const ext = mime.includes("mp4") ? "mp4" : mime.includes("webm") ? "webm" : mime.includes("png") ? "png" : mime.includes("webp") ? "webp" : "jpg";
    const fileName = `${uid()}.${ext}`;

    if (b64.length * 0.75 <= IMG_INLINE_MAX) {
      await storage.set(`uploads/${fileName}`, b64);
      return json(200, { url: "/uploads/" + fileName, mime, channel: "inline" });
    }

    // 大图：分成 600KB 一片（base64 后约 800KB，稳在 Git 单文件限制内）
    const bin = atob(b64);
    const total = bin.length;
    const parts = Math.ceil(total / IMG_INLINE_MAX);
    for (let i = 0; i < parts; i++) {
      const slice = bin.slice(i * IMG_INLINE_MAX, Math.min((i + 1) * IMG_INLINE_MAX, total));
      dropBlob(`uploads/${fileName}/part-${i}`);
      await storage.set(`uploads/${fileName}/part-${i}`, btoa(slice));
    }
    await storage.set(`uploads/${fileName}/meta`, JSON.stringify({ size: total, parts, mime, ext }));
    return json(200, { url: "/uploads/" + fileName, mime, channel: "chunked" });
  }

  if (route.startsWith("/uploads/") && (req.method === "GET" || req.method === "HEAD")) {
    const name = route.slice("/uploads/".length).split("/").pop() || "";
    const ext = (name.split(".").pop() || "").toLowerCase();

    // 列表页缩略图：?w=480 时现生成并缓存一张小图，避免每条帖子都下一张原图。
    // 只对 jpg/png/webp 生效，gif 保留动画走原图。
    const wantW = thumbBucket(url.searchParams.get("w"));
    if (wantW && ["jpg", "jpeg", "png", "webp"].includes(ext)) {
      const thumb = await getOrMakeThumb(storage, name, wantW);
      if (thumb) {
        const th = {
          ...CORS,
          "Content-Type": "image/jpeg",
          "Cache-Control": "public, max-age=2592000, immutable",
          "Content-Length": String(thumb.length),
        };
        if (req.method === "HEAD") return new Response(null, { status: 200, headers: th });
        return new Response(thumb, { status: 200, headers: th });
      }
      // 生成失败就退回原图，不要让图片变成 404
    }

    const headers = {
      ...CORS,
      "Content-Type": MIME[ext] || "application/octet-stream",
      // 上传文件名是 uuid，内容永不覆写，可以放心锁一年，客户端不必每次回源校验
      "Cache-Control": "public, max-age=31536000, immutable",
      "Accept-Ranges": "bytes",
    };

    // 单文件（长 base64）：解码一次并缓存，同一画面反复拉取不再重新解码
    const single = await loadBlob(storage, `uploads/${name}`);
    if (single) {
      const { start, end, status } = parseRange(req.headers.get("range"), single.length);
      if (status === 416) {
        return new Response(null, { status: 416, headers: { ...headers, "Content-Range": `bytes */${single.length}` } });
      }
      if (status === 206) headers["Content-Range"] = `bytes ${start}-${end}/${single.length}`;
      headers["Content-Length"] = String(end - start + 1);
      if (req.method === "HEAD") return new Response(null, { status, headers });
      return new Response(single.subarray(start, end + 1), { status, headers });
    }

    // 分片存的大图：读回所有片拼成完整文件
    const rawMeta = await storage.get(`uploads/${name}/meta`);
    if (!rawMeta) return json(404, { message: "文件不存在" });
    let meta;
    try {
      meta = JSON.parse(typeof rawMeta === "string" ? rawMeta : new TextDecoder().decode(rawMeta));
    } catch {
      return json(500, { message: "文件索引损坏" });
    }
    const parts = Number(meta.parts || 0);
    const size = Number(meta.size || 0);
    const buf = new Uint8Array(size);
    let at = 0;
    for (let i = 0; i < parts; i++) {
      const piece = await loadBlob(storage, `uploads/${name}/part-${i}`);
      if (!piece) return json(500, { message: "文件分片缺失，请重新上传" });
      buf.set(piece, at);
      at += piece.length;
    }
    return new Response(buf.subarray(0, at), {
      headers: { ...headers, "Content-Type": meta.mime || headers["Content-Type"] },
    });
  }

  // ——— 数据迁移 ———

  // ——— 内测问卷 ———
  if (route === "/api/survey" && req.method === "POST") {
    const body = await readBody(req);
    const code = normInviteCode(body.code || "");
    if (!code) return json(400, { message: "请填内测邀请码" });
    const slot = db.invites.find((i) => normInviteCode(i.code) === code);
    if (!slot) return json(400, { message: "这个邀请码不在内测名单里，核对一下大小写和中间的横杠" });
    if (slot.group !== "android" && slot.group !== "ios") return json(200, { ok: true, seq: 0, test: true });
    const rating = Number(body.rating || 0);
    if (!(rating >= 1 && rating <= 5)) return json(400, { message: "先给个体验评分吧" });
    const nickname = String(body.nickname || "").trim().slice(0, 30);
    if (!nickname) return json(400, { message: "留个称呼吧，方便认人" });
    if (!db.surveys) db.surveys = [];
    if (db.surveys.some((s) => s.code === code)) return json(409, { message: "这个码已经填过了，不用重复提交" });
    const rec = {
      id: uid(),
      code,
      group: slot.group,
      nickname,
      device: String(body.device || "").trim().slice(0, 60),
      rating,
      likes: Array.isArray(body.likes) ? body.likes.slice(0, 8).map(String) : [],
      problems: Array.isArray(body.problems) ? body.problems.slice(0, 8).map(String) : [],
      comment: String(body.comment || "").trim().slice(0, 500),
      contact: String(body.contact || "").trim().slice(0, 80),
      willing: String(body.willing || "").slice(0, 20),
      registered: Boolean(slot.usedBy),
      createdAt: new Date().toISOString(),
    };
    db.surveys.push(rec);
    await saveDb();
    return json(200, { ok: true, seq: db.surveys.length });
  }

  if (route === "/api/survey/summary" && req.method === "GET") {
    if ((url.searchParams.get("key") || "") !== SURVEY_KEY) return json(403, { message: "无权访问" });
    const list = (db.surveys || []).filter((s) => s.group === "android" || s.group === "ios");
    const byGroup = (g) => {
      const total = db.invites.filter((i) => i.group === g).length;
      return {
        total,
        filled: list.filter((s) => s.group === g).length,
        registered: db.invites.filter((i) => i.group === g && i.usedBy).length,
      };
    };
    const avg = list.length ? list.reduce((a, s) => a + s.rating, 0) / list.length : 0;
    return json(200, {
      ok: true,
      total: list.length,
      averageRating: Number(avg.toFixed(2)),
      android: byGroup("android"),
      ios: byGroup("ios"),
      items: list,
    });
  }

  if (route === "/api/survey/export" && req.method === "GET") {
    if ((url.searchParams.get("key") || "") !== SURVEY_KEY) return json(403, { message: "无权访问" });
    const list = (db.surveys || []).filter((s) => s.group === "android" || s.group === "ios");
    const esc = (v) => `"${String(v == null ? "" : v).replace(/"/g, '""')}"`;
    const head = ["邀请码", "平台", "昵称", "机型", "评分", "喜欢的功能", "遇到的问题", "想说的话", "联系方式", "继续参与", "已注册", "提交时间"];
    const rows = [head.map(esc).join(",")];
    for (const s of list) {
      rows.push([
        s.code,
        s.group === "android" ? "安卓" : "iOS",
        s.nickname, s.device, s.rating,
        (s.likes || []).join(" / "), (s.problems || []).join(" / "),
        s.comment, s.contact, s.willing,
        s.registered ? "是" : "否",
        s.createdAt,
      ].map(esc).join(","));
    }
    return new Response("\ufeff" + rows.join("\n"), {
      status: 200,
      headers: {
        ...CORS,
        "Content-Type": "text/csv; charset=utf-8",
        "Content-Disposition": 'attachment; filename="hi-swifties-survey.csv"',
        "Cache-Control": "no-store",
      },
    });
  }


  if (route === "/admin/survey/prune" && req.method === "POST") {
    if ((url.searchParams.get("key") || "") !== SURVEY_KEY) return json(403, { message: "无权访问" });
    const before = (db.surveys || []).length;
    db.surveys = (db.surveys || []).filter((s) => s.group === "android" || s.group === "ios");
    await saveDb();
    return json(200, { ok: true, removed: before - db.surveys.length, left: db.surveys.length });
  }

  // ——— 批量补货：一次生成 N 个内测码（iOS / 安卓各自成池）———
  if (route === "/admin/invite/generate" && req.method === "POST") {
    const body = await readBody(req);
    const group = body.group === "ios" ? "ios" : "android";
    const count = Math.max(1, Math.min(Number(body.count || 20), 200));
    const prefix = (String(body.prefix || (group === "ios" ? "I-" : "A-")).toUpperCase()).slice(0, 6);
    const charset = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"; // 去掉 O/0/I/1，避免抄错
    const exists = new Set(db.invites.map((i) => i.code));
    const added = [];
    let guard = 0;
    while (added.length < count && guard < count * 50) {
      guard++;
      let raw = "";
      for (let k = 0; k < 6; k++) raw += charset[Math.floor(Math.random() * charset.length)];
      const code = prefix + raw;
      if (exists.has(code)) continue;
      exists.add(code);
      db.invites.push({
        code, group, reusable: false,
        note: String(body.note || (group === "ios" ? "内测·iOS 补货" : "内测·安卓 补货")).slice(0, 80),
        usedBy: null, usedAt: null, assignedTo: null, assignedAt: null,
      });
      added.push(code);
    }
    await saveDb();
    const pool = (g) => {
      const list = db.invites.filter((i) => i.group === g);
      return {
        total: list.length,
        used: list.filter((i) => i.usedBy).length,
        left: list.filter((i) => !i.usedBy && !i.assignedTo).length,
      };
    };
    return json(200, { ok: true, group, added, pool: pool(group), all: pool("android"), ios: pool("ios") });
  }

  // 站长专用码：可重复注册，不占用内测名额
  if (route === "/admin/invite/add" && req.method === "POST") {
    if ((url.searchParams.get("key") || "") !== SURVEY_KEY) return json(403, { message: "无权访问" });
    const body = await readBody(req);
    const code = String(body.code || "").trim().toUpperCase();
    if (!code) return json(400, { message: "缺少 code" });
    if (db.invites.some((i) => i.code === code)) return json(409, { message: "这个码已经在库里了" });
    db.invites.push({
      code,
      group: body.group || "owner",
      reusable: body.reusable !== false,
      note: body.note || "站长专用",
      usedBy: null,
      usedAt: null,
    });
    await saveDb();
    return json(200, { ok: true, code, total: db.invites.length });
  }

  // ——— 审核台登录（密码换会话，页面里不用暴露站长密钥）———
  if (route === "/admin/login" && req.method === "POST") {
    const body = await readBody(req);
    const pass = String(body.password || "");
    const stored = db.adminPass;
    let ok = false;
    if (stored && stored.hash && stored.salt) {
      ok = (await hashPassword(pass, stored.salt)) === stored.hash;
    } else {
      ok = pass === ADMIN_PASS;
    }
    if (!ok) {
      const ip = clientIpOf(req);
      log(`[admin/login] 密码错误 ip=${ip} at=${new Date().toISOString()} len=${pass.length}`);
      return json(401, { message: "密码不对" });
    }
    if (!Array.isArray(db.adminSessions)) db.adminSessions = [];
    const now = Date.now();
    // 只清过期会话；上限放到 200，避免审核员互相把对方顶下线
    db.adminSessions = db.adminSessions.filter((x) => x.expiresAt > now);
    if (db.adminSessions.length > 200) db.adminSessions = db.adminSessions.slice(-200);
    const token = [...crypto.getRandomValues(new Uint8Array(24))].map((b) => b.toString(16).padStart(2, "0")).join("");
    db.adminSessions.push({ token, createdAt: new Date().toISOString(), expiresAt: now + 7 * 24 * 3600 * 1000 });
    await saveDb();
    return json(200, { ok: true, token, expiresAt: now + 7 * 24 * 3600 * 1000 });
  }

  // ——— 站长后台：账号与内容管理（x-survey-key / ?key= / 审核台会话）———
  {
    const adminKey = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    const sessionToken = String(req.headers.get("x-admin-token") || "");
    const hasSession = sessionToken && (db.adminSessions || []).some((x) => x.token === sessionToken && x.expiresAt > Date.now());
    const isAdmin = adminKey === SURVEY_KEY || hasSession;

    if (route.startsWith("/admin/") && !isAdmin) {
      return json(403, { message: "无权访问" });
    }

  
  // 鸣谢名单维护：加人、隐藏、恢复（站长 key）
  if (route === "/admin/supporters" && req.method === "GET") {
    const adminKey = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (adminKey !== SURVEY_KEY) return json(403, { message: "无权操作" });
    return json(200, { items: Array.isArray(db.supporters) ? db.supporters : [] });
  }
  if (route === "/admin/supporter/add" && req.method === "POST") {
    const adminKey = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (adminKey !== SURVEY_KEY) return json(403, { message: "无权操作" });
    const body = await readBody(req);
    const name = String(body.name || "").trim();
    if (!name) return json(400, { message: "请填写名字" });
    if (!Array.isArray(db.supporters)) db.supporters = [];
    const item = {
      id: uid(),
      name,
      role: String(body.role || "").trim(),
      note: String(body.note || "").trim(),
      tier: String(body.tier || "normal"),
      hidden: false,
      createdAt: new Date().toISOString(),
    };
    db.supporters.push(item);
    await saveDb();
    return json(200, item);
  }
  if (route === "/admin/supporter/toggle" && req.method === "POST") {
    const adminKey = String(req.headers.get("x-survey-key") || url.searchParams.get("key") || "");
    if (adminKey !== SURVEY_KEY) return json(403, { message: "无权操作" });
    const body = await readBody(req);
    const item = (db.supporters || []).find((x) => x.id === String(body.id || ""));
    if (!item) return json(404, { message: "没有这个人" });
    item.hidden = body.hidden === undefined ? !item.hidden : Boolean(body.hidden);
    await saveDb();
    return json(200, item);
  }

  if (route === "/admin/overview" && req.method === "GET") {
      const pendingCreators = db.users.filter((u) => u.creatorStatus === "pending").length;
      const recent = (arr, n) => (arr || []).slice(-n).reverse();
      return json(200, {
        ok: true,
        users: db.users.length,
        banned: db.users.filter((u) => u.banned).length,
        posts: db.posts.length,
        comments: db.comments.length,
        videos: (db.videos || []).length,
        pendingCreators,
        invites: {
          android: {
            total: db.invites.filter((i) => i.group === "android").length,
            used: db.invites.filter((i) => i.group === "android" && i.usedBy).length,
            assigned: db.invites.filter((i) => i.group === "android" && i.assignedTo && !i.usedBy).length,
          },
          ios: {
            total: db.invites.filter((i) => i.group === "ios").length,
            used: db.invites.filter((i) => i.group === "ios" && i.usedBy).length,
            assigned: db.invites.filter((i) => i.group === "ios" && i.assignedTo && !i.usedBy).length,
          },
        },
        latest: {
          posts: recent(db.posts, 3).map((p) => ({ id: p.id, authorName: p.authorName, content: String(p.content || "").slice(0, 80), createdAt: p.createdAt })),
          users: recent(db.users, 3).map((u) => ({ nickname: u.nickname, email: u.email, createdAt: u.createdAt })),
        },
      });
    }

    // ——— 审核员登录链接：按人建会话，谁掉线不会互相影响 ———
    if (route === "/admin/sessions" && req.method === "GET") {
      const now = Date.now();
      return json(200, {
        items: (db.adminSessions || [])
          .filter((x) => x.expiresAt > now)
          .map((x) => ({ name: x.name || "未命名", createdAt: x.createdAt, expiresAt: x.expiresAt, tail: String(x.token).slice(-6) }))
          .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt)),
      });
    }

    if (route === "/admin/session/create" && req.method === "POST") {
      const body = await readBody(req);
      const name = String(body.name || "").trim().slice(0, 20);
      if (!name) return json(400, { message: "先写这句话是谁在用" });
      if (!Array.isArray(db.adminSessions)) db.adminSessions = [];
      db.adminSessions = db.adminSessions.filter((x) => x.expiresAt > Date.now());
      const now = Date.now();
      const token = [...crypto.getRandomValues(new Uint8Array(24))].map((b) => b.toString(16).padStart(2, "0")).join("");
      const days = Math.max(1, Math.min(Number(body.days || 30), 180));
      db.adminSessions.push({ token, name, createdAt: new Date().toISOString(), expiresAt: now + days * 24 * 3600 * 1000 });
      await saveDb();
      const origin = String(req.headers.get("origin") || "").replace(/\/admin.*$/, "") ||
        "https://hi-swifties.43-134-216-151.sslip.io";
      return json(200, { ok: true, name, token, days, link: `${origin}/admin/#token=${token}` });
    }

    if (route === "/admin/session/revoke" && req.method === "POST") {
      const body = await readBody(req);
      const tail = String(body.tail || "").slice(-6);
      if (!tail) return json(400, { message: "缺少会话标识" });
      const before = (db.adminSessions || []).length;
      db.adminSessions = (db.adminSessions || []).filter((x) => String(x.token).slice(-6) !== tail);
      await saveDb();
      return json(200, { ok: true, removed: before - db.adminSessions.length });
    }

    if (route === "/admin/password" && req.method === "POST") {
      const body = await readBody(req);
      const oldPass = String(body.oldPassword || "");
      const newPass = String(body.newPassword || "");
      if (newPass.length < 8) return json(400, { message: "新密码至少 8 位" });
      const stored = db.adminPass;
      const okOld = stored && stored.hash
        ? (await hashPassword(oldPass, stored.salt)) === stored.hash
        : oldPass === ADMIN_PASS;
      if (!okOld) return json(401, { message: "原密码不对" });
      const salt = [...crypto.getRandomValues(new Uint8Array(8))].map((b) => b.toString(16).padStart(2, "0")).join("");
      db.adminPass = { salt, hash: await hashPassword(newPass, salt), updatedAt: new Date().toISOString() };
      // 只保留发起改密的这台设备，其他会话作废（不再一刀切把所有人踢掉）
      const mine = String(req.headers.get("x-admin-token") || "");
      db.adminSessions = (db.adminSessions || []).filter((x) => x.expiresAt > Date.now() && x.token === mine);
      await saveDb();
      return json(200, { ok: true, message: "密码已更新，其他设备需重新登录" });
    }

    if (route === "/admin/videos" && req.method === "GET") {
      const limit = Math.min(Number(url.searchParams.get("limit") || 100), 500);
      return json(200, {
        items: (db.videos || []).slice(-limit).reverse().map((v) => ({
          id: v.id, authorName: v.authorName, title: v.title, kind: v.kind,
          url: v.url || "", poster: v.poster || "", createdAt: v.createdAt,
        })),
      });
    }

    if (route === "/admin/post/delete" && req.method === "POST") {
      const body = await readBody(req);
      const id = String(body.id || "");
      const idx = db.posts.findIndex((p) => p.id === id);
      if (idx < 0) return json(404, { message: "帖子不存在" });
      db.posts.splice(idx, 1);
      db.comments = (db.comments || []).filter((c) => c.postId !== id);
      await saveDb();
      return json(200, { ok: true, id });
    }

    if (route === "/admin/video/delete" && req.method === "POST") {
      const body = await readBody(req);
      const id = String(body.id || "");
      const idx = (db.videos || []).findIndex((v) => v.id === id);
      if (idx < 0) return json(404, { message: "视频不存在" });
      db.videos.splice(idx, 1);
      db.comments = (db.comments || []).filter((c) => c.postId !== "video:" + id);
      await saveDb();
      return json(200, { ok: true, id });
    }

    if (route === "/admin/invite/release" && req.method === "POST") {
      const body = await readBody(req);
      const code = String(body.code || "").trim().toUpperCase();
      const slot = db.invites.find((i) => i.code === code);
      if (!slot) return json(404, { message: "没有这个码" });
      if (slot.usedBy) return json(409, { message: "码已被注册，不能释放" });
      slot.assignedTo = null;
      slot.assignedAt = null;
      await saveDb();
      return json(200, { ok: true, code, message: "已回收为未发放" });
    }

    if (route === "/admin/stats" && req.method === "GET") {
      return json(200, {
        ok: true,
        users: db.users.length,
        banned: db.users.filter((u) => u.banned).length,
        posts: db.posts.length,
        comments: db.comments.length,
        videos: db.videos.length,
        invites: db.invites.length,
        invitesUsed: db.invites.filter((i) => i.usedBy).length,
        inviteFree: INVITE_FREE,
      });
    }

    if (route === "/admin/users" && req.method === "GET") {
      const items = db.users.map((u) => ({
        id: u.id,
        email: u.email,
        nickname: u.nickname,
        createdAt: u.createdAt,
        banned: !!u.banned,
        bannedReason: u.bannedReason || null,
        inviteCode: u.inviteCode || null,
        creatorStatus: u.creatorStatus || null,
        posts: db.posts.filter((p) => p.authorId === u.id).length,
      }));
      return json(200, { items });
    }

    if (route === "/admin/user/ban" && req.method === "POST") {
      const body = await readBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const user = db.users.find((u) => u.email === email);
      if (!user) return json(404, { message: "没有这个账号" });
      user.banned = true;
      user.bannedReason = String(body.reason || "站长停用");
      user.token = null; // 立即踢下线
      await saveDb();
      return json(200, { ok: true, email, banned: true });
    }

    if (route === "/admin/user/unban" && req.method === "POST") {
      const body = await readBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const user = db.users.find((u) => u.email === email);
      if (!user) return json(404, { message: "没有这个账号" });
      user.banned = false;
      user.bannedReason = null;
      await saveDb();
      return json(200, { ok: true, email, banned: false });
    }

    // 彻底删除账号：连带清掉他发的帖子、评论、点赞记录
    if (route === "/admin/user/delete" && req.method === "POST") {
      const body = await readBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const i = db.users.findIndex((u) => u.email === email);
      if (i < 0) return json(404, { message: "没有这个账号" });
      const [gone] = db.users.splice(i, 1);
      db.posts = db.posts.filter((p) => p.authorId !== gone.id);
      db.comments = (db.comments || []).filter((c) => c.authorId !== gone.id);
      db.videos = (db.videos || []).filter((v) => v.authorId !== gone.id);
      await saveDb();
      return json(200, { ok: true, email, deleted: true });
    }

    if (route === "/admin/comments" && req.method === "GET") {
      const limit = Math.min(Number(url.searchParams.get("limit") || 100), 500);
      return json(200, {
        items: db.comments.slice(-limit).reverse().map((c) => ({
          id: c.id, postId: c.postId, authorName: c.authorName,
          authorId: c.authorId, content: c.content, createdAt: c.createdAt,
        })),
      });
    }

    if (route === "/admin/comment/delete" && req.method === "POST") {
      const body = await readBody(req);
      const id = String(body.id || "");
      const idx = (db.comments || []).findIndex((c) => c.id === id);
      if (idx < 0) return json(404, { message: "评论不存在" });
      const [gone] = db.comments.splice(idx, 1);
      const post = db.posts.find((p) => p.id === gone.postId);
      if (post) post.comments = Math.max(0, (post.comments || 0) - 1);
      await saveDb();
      return json(200, { ok: true, id });
    }

    if (route === "/admin/posts" && req.method === "GET") {
      const limit = Math.min(Number(url.searchParams.get("limit") || 100), 500);
      return json(200, {
        items: db.posts.slice(-limit).reverse().map((p) => ({
          id: p.id, authorId: p.authorId, authorName: p.authorName,
          content: p.content, images: p.images, createdAt: p.createdAt,
        })),
      });
    }

    // 老视频重新规整：之前直传的 30–40MB 原片，转成 720p 后播放明显更快
    if (route === "/admin/video/optimize" && req.method === "POST") {
      const body = await readBody(req);
      const only = String(body.id || "");
      const list = (db.videos || []).filter((v) => !only || v.id === only);
      const queued = [];
      for (const v of list) {
        const u = String(v.url || "").split("/v/")[1];
        if (!u) continue;
        const id = u.replace(/\.(mp4|mov|webm)$/i, "");
        const rawMeta = await storage.get(`videos/${id}/meta`);
        if (!rawMeta) continue;
        let meta;
        try { meta = JSON.parse(typeof rawMeta === "string" ? rawMeta : new TextDecoder().decode(rawMeta)); } catch { continue; }
        if (meta.optimized || meta.transcoded) continue;
        queueTranscode(id, Number(meta.size || 0));
        queued.push(id);
      }
      return json(200, { ok: true, queued });
    }

    if (route === "/admin/invites" && req.method === "GET") {
      return json(200, {
        items: db.invites.map((i) => ({
          code: i.code, group: i.group, reusable: !!i.reusable,
          usedBy: i.usedBy || null, usedAt: i.usedAt || null,
          assignedTo: i.assignedTo || null, assignedAt: i.assignedAt || null,
        })),
      });
    }

    // 黄V申请列表：status=pending 只看待审
    if (route === "/admin/creators" && req.method === "GET") {
      const onlyPending = url.searchParams.get("status") === "pending";
      const items = db.users
        .filter((u) => (onlyPending ? u.creatorStatus === "pending" : !!u.creatorStatus))
        .map((u) => ({
          email: u.email,
          nickname: u.nickname,
          status: u.creatorStatus,
          appliedAt: u.creatorAppliedAt || null,
          creatorSince: u.creatorSince || null,
          followers: followerCount(u.id),
        }));
      return json(200, { items });
    }

    if (route === "/admin/creator/review" && req.method === "POST") {
      const body = await readBody(req);
      const email = String(body.email || "").trim().toLowerCase();
      const user = db.users.find((u) => u.email === email);
      if (!user) return json(404, { message: "没有这个账号" });
      if (body.approve === false) {
        user.creatorStatus = "rejected";
        user.creatorSince = null;
      } else {
        user.creatorStatus = "approved";
        user.creatorSince = new Date().toISOString();
      }
      await saveDb();
      return json(200, { ok: true, email, status: user.creatorStatus });
    }
  }

  if (route === "/admin/import" && req.method === "POST") {
    if (db.users.length > 0 || db.invites.length > 0) return json(409, { message: "库里已有数据，拒绝覆盖" });
    const body = await readBody(req);
    if (!body || !Array.isArray(body.users)) return json(400, { message: "数据格式不对" });
    db = Object.assign(structuredClone(EMPTY), body);
    await saveDb();
    return json(200, { ok: true, users: db.users.length, posts: db.posts.length, invites: db.invites.length });
  }

  // —— 猜歌 PK 榜：只记过关局，按用时升序 ——
  const guessWeekKey = (d = new Date()) => {
    const t = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), d.getUTCDate()));
    const day = t.getUTCDay() || 7;
    t.setUTCDate(t.getUTCDate() + 4 - day);
    const yearStart = new Date(Date.UTC(t.getUTCFullYear(), 0, 1));
    const week = Math.ceil(((t - yearStart) / 86400000 + 1) / 7);
    return `${t.getUTCFullYear()}-W${String(week).padStart(2, "0")}`;
  };

  if (route === "/api/guess/score" && req.method === "POST") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "先登录再上 PK 榜" });
    const body = await readBody(req);
    const correct = Number(body.correct);
    const total = Number(body.total);
    const timeSec = Number(body.timeSec);
    if (!Number.isFinite(correct) || !Number.isFinite(total) || !Number.isFinite(timeSec)) {
      return json(400, { message: "成绩格式不对" });
    }
    if (correct < 2 || total < 1 || total > 5 || timeSec < 5 || timeSec > 3600) {
      return json(400, { message: "只有过关局才能上榜" });
    }
    const weekKey = guessWeekKey();
    const item = {
      id: uid(),
      userId: user.id,
      name: user.nickname || "Swiftie",
      avatar: user.avatar || "",
      level: Math.max(1, Math.min(99, Number(body.level) || 1)),
      correct,
      total,
      timeSec: Math.floor(timeSec),
      era: String(body.era || "").slice(0, 40),
      stage: String(body.stage || "").slice(0, 20),
      weekKey,
      bestAt: new Date().toISOString(),
    };
    if (!Array.isArray(db.guessScores)) db.guessScores = [];
    if (db.guessScores.length > 2000) {
      db.guessScores = db.guessScores.slice(-2000);
    }
    const old = db.guessScores.find((x) => x.userId === user.id && x.weekKey === weekKey);
    if (!old) {
      db.guessScores.push(item);
    } else if (item.timeSec < old.timeSec || (item.timeSec === old.timeSec && item.correct > old.correct)) {
      Object.assign(old, item, { id: old.id });
    }
    await saveDb();
    return json(200, { ok: true, weekKey });
  }

  const GUESS_ERA_LABEL = {
    debut: "Debut", fearless: "Fearless", speak_now: "Speak Now", red: "Red",
    "1989": "1989", reputation: "reputation", lover: "Lover", folklore: "folklore",
    evermore: "evermore", midnights: "Midnights", ttpd: "TTPD", showgirl: "Showgirl",
  };

  if (route === "/api/guess/leaderboard" && req.method === "GET") {
    const period = url.searchParams.get("period") === "all" ? "all" : "week";
    const weekKey = guessWeekKey();
    const all = (Array.isArray(db.guessScores) ? db.guessScores : [])
      .filter((x) => period === "all" || x.weekKey === weekKey);
    const sorted = all.slice().sort((a, b) =>
      a.timeSec - b.timeSec || b.correct - a.correct || String(a.bestAt).localeCompare(String(b.bestAt))
    );
    const user = currentUser(req);
    const rows = sorted.slice(0, 30).map((x, i) => ({
      rank: i + 1, name: x.name, avatar: x.avatar, level: x.level,
      correct: x.correct, timeSec: x.timeSec, era: GUESS_ERA_LABEL[x.era] || x.era, me: false,
    }));
    let me = null;
    if (user) {
      const idx = sorted.findIndex((x) => x.userId === user.id);
      if (idx >= 0) {
        const x = sorted[idx];
        me = { rank: idx + 1, name: x.name, avatar: x.avatar, level: x.level,
          correct: x.correct, timeSec: x.timeSec, era: GUESS_ERA_LABEL[x.era] || x.era, me: true };
      }
    }
    return json(200, { period, weekKey, rows, me });
  }

  if (route === "/health") {
    return json(200, { ok: true, users: db.users.length, posts: db.posts.length, videos: db.videos.length });
  }

  if (route === "/" || route === "/api") {
    return json(200, { ok: true, service: "Hi, Swifties API", inviteFree: INVITE_FREE });
  }

  return json(404, { message: "接口不存在" });
}

  return { handle };
}
