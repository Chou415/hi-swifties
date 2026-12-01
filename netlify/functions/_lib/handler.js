// Hi, Swifties 后端 · EdgeOne Makers (Node Functions) 版
// 存储用 @edgeone/pages-blob，接口与 server/index.js 完全一致

import { getStore } from "@netlify/blobs";

const INVITE_FREE = process.env.INVITE_FREE === "1";
const SURVEY_KEY = process.env.SURVEY_KEY || "swifties-survey-2026";

const EMPTY = {
  users: [],
  posts: [],
  videos: [],
  comments: [],
  follows: [],
  notifications: [],
  news: [],
  likes: {},
  bookmarks: {},
  invites: [],
  surveys: [],
};

let db = structuredClone(EMPTY);
let loaded = false;

// Blobs 的访问凭据带有效期。模块级只建一次 store，会把冷启动时的令牌一直用到过期，
// 之后就报 "Failed to decode token: Token expired"，所有写操作全部失败。
// 所以这里每次用时重新取一次（60 秒内复用），并在令牌失效时强制重建后重试一次。
let blobStoreCache = null;
let blobStoreAt = 0;

function isTokenExpired(e) {
  const msg = String((e && (e.message || e.errorMessage || e)) || "");
  return /token/i.test(msg) && /(expir|decode|invalid)/i.test(msg);
}

function blobStore(force = false) {
  const now = Date.now();
  if (force || !blobStoreCache || now - blobStoreAt > 60_000) {
    blobStoreCache = getStore("hi-swifties");
    blobStoreAt = now;
  }
  return blobStoreCache;
}

async function blobGet(key) {
  try {
    return await blobStore().get(key);
  } catch (e) {
    if (!isTokenExpired(e)) throw e;
    console.error("[db] 令牌过期，重建 store 重试读取");
    return await blobStore(true).get(key);
  }
}

async function blobSet(key, value) {
  try {
    return await blobStore().set(key, value);
  } catch (e) {
    if (!isTokenExpired(e)) throw e;
    console.error("[db] 令牌过期，重建 store 重试写入");
    return await blobStore(true).set(key, value);
  }
}

// 读失败必须抛出：以前吞掉异常会把 db 当成空库，之后任何一次写操作都会用空库覆盖线上数据。
async function loadDb() {
  if (loaded) return db;
  const raw = await blobGet("db");
  if (raw) {
    const text = typeof raw === "string" ? raw : new TextDecoder().decode(raw);
    db = Object.assign(structuredClone(EMPTY), JSON.parse(text));
  }
  loaded = true;
  return db;
}

async function saveDb() {
  await blobSet("db", JSON.stringify(db));
}

function uid() {
  return crypto.randomUUID();
}

async function hashPassword(password, salt) {
  const buf = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(salt + password));
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function publicUser(u) {
  if (!u) return null;
  return {
    id: u.id,
    email: u.email,
    nickname: u.nickname,
    bio: u.bio || "",
    avatar: u.avatar || "",
    createdAt: u.createdAt,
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
// 视频走原始二进制上传：Netlify 请求体上限 6MB，留一点余量给 header
const MAX_VIDEO_UPLOAD = 4608 * 1024; // 4.5MB，实测 Netlify 请求体 4.8MB 左右被 413

export async function handle(req) {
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
  await loadDb();
  const url = new URL(req.url);
  const route = url.pathname.replace(/\/+$/, "") || "/";

  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: { ...CORS, "Access-Control-Max-Age": "86400" } });
  }

  // ——— 账号 ———
  if (route === "/auth/register" && req.method === "POST") {
    const body = await readBody(req);
    const email = String(body.email || "").trim().toLowerCase();
    const nickname = String(body.nickname || "").trim();
    const password = String(body.password || "");
    if (!email || !nickname || !password) return json(400, { message: "请填写完整注册信息" });
    if (password.length < 6) return json(400, { message: "密码至少 6 位" });
    if (db.users.some((u) => u.email === email)) return json(409, { message: "邮箱已注册" });

    let slot = null;
    if (!INVITE_FREE) {
      const inviteCode = String(body.inviteCode || body.code || "").replace(/\s+/g, "").toUpperCase();
      if (!inviteCode) return json(400, { message: "还需要内测邀请码" });
      slot = db.invites.find((i) => i.code === inviteCode);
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
    return json(200, { token: user.token, user: publicUser(user) });
  }

  if (route === "/auth/login" && req.method === "POST") {
    const body = await readBody(req);
    const email = String(body.email || "").trim().toLowerCase();
    const password = String(body.password || "");
    const user = db.users.find((u) => u.email === email);
    if (!user || (await hashPassword(password, user.salt)) !== user.passwordHash) {
      return json(401, { message: "邮箱或密码不正确" });
    }
    if (!user.token) user.token = uid().replace(/-/g, "");
    await saveDb();
    return json(200, { token: user.token, user: publicUser(user) });
  }

  if (route === "/auth/me" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录已过期" });
    return json(200, { user: publicUser(user) });
  }

  // 修改个人资料：昵称 / 简介 / 头像（头像只收 http 网络地址，本地路径不入库）
  if (route === "/auth/profile" && (req.method === "POST" || req.method === "PATCH")) {
    const body = await readBody(req);
    const user = currentUser(req);
    if (!user) return json(401, { message: "登录已过期，先重新登录" });
    const nickname = String(body.nickname ?? "").trim();
    if (nickname.isNotEmpty) user.nickname = nickname;
    if (body.bio != null) user.bio = String(body.bio ?? "").trim();
    if (body.avatar != null) {
      const avatar = String(body.avatar ?? "").trim();
      if (avatar.startsWith("http")) user.avatar = avatar;
    }
    await saveDb();
    return json(200, { token: user.token, user: publicUser(user) });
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

  // ——— 帖子 ———
  if (route === "/api/posts" && req.method === "GET") {
    const limit = Number(url.searchParams.get("limit") || 50);
    return json(200, { items: db.posts.slice(0, limit) });
  }

  if (route === "/api/posts" && req.method === "POST") {
    const body = await readBody(req);
    const author = authorOf(req);
    const post = {
      id: uid(),
      authorId: author.id,
      authorName: body.authorName || author.name,
      authorAvatar: body.authorAvatar || author.avatar,
      content: String(body.content || ""),
      images: Array.isArray(body.images) ? body.images : [],
      tag: body.tag || null,
      time: "刚刚",
      likes: 0,
      comments: 0,
      bookmarks: 0,
      createdAt: new Date().toISOString(),
    };
    if (!post.content.trim()) return json(400, { message: "正文不能为空" });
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
      const map = action === "like" ? db.likes : db.bookmarks;
      const user = currentUser(req) || { id: "guest" };
      const key = `${action}:${postId}`;
      const users = map[key] || [];
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      map[key] = users;
      if (action === "like") post.likes = Math.max(0, (post.likes || 0) + (idx >= 0 ? -1 : 1));
      else post.bookmarks = Math.max(0, (post.bookmarks || 0) + (idx >= 0 ? -1 : 1));
      await saveDb();
      return json(200, post);
    }
  }

  // ——— 评论 ———
  {
    const m = route.match(/^\/api\/posts\/([^/]+)\/comments$/);
    if (m && req.method === "GET") {
      return json(200, { items: db.comments.filter((c) => c.postId === m[1]) });
    }
    if (m && req.method === "POST") {
      const body = await readBody(req);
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
      const user = currentUser(req) || { id: "guest" };
      const key = `clike:${m[1]}`;
      const users = db.likes[key] || [];
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      db.likes[key] = users;
      comment.likes = Math.max(0, (comment.likes || 0) + (idx >= 0 ? -1 : 1));
      await saveDb();
      return json(200, comment);
    }
  }

  // ——— 视频 ———
  // —— 视频直传 GitHub Releases：给已登录用户下发上传凭据 ——
  // token 存在服务端环境变量里，不进 APK；用户拿不到就不用登录。
  if (route === "/api/video/upload-config" && req.method === "GET") {
    const viewer = currentUser(req);
    if (!viewer) return json(401, { message: "先登录再上传视频" });
    const ghToken = String(process.env.GH_MEDIA_TOKEN || "").trim();
    const repo = String(process.env.GH_MEDIA_REPO || "Chou415/hi-swifties-media").trim();
    const tag = String(process.env.GH_MEDIA_TAG || "videos").trim();
    if (!ghToken) return json(503, { message: "超过 4.5MB 的大视频通道还没开，先剪到 4.5MB 以内，或贴外链" });
    return json(200, { repo, tag, token: ghToken });
  }

  if (route === "/api/videos" && req.method === "GET") {
    const limit = Number(url.searchParams.get("limit") || 200);
    const viewer = currentUser(req);
    const items = db.videos.slice(0, limit).map((v) => {
      const likedUsers = db.likes[`video:${v.id}`] || [];
      return Object.assign({}, v, { liked: viewer ? likedUsers.includes(viewer.id) : false });
    });
    return json(200, { items });
  }

  if (route === "/api/videos" && req.method === "POST") {
    const body = await readBody(req);
    const author = authorOf(req);
    const video = {
      id: uid(),
      title: String(body.title || "").trim(),
      description: String(body.description || "").trim(),
      type: body.type || "mv",
      coverAsset: body.coverAsset || "",
      url: body.url || "",
      duration: body.duration || "--:--",
      date: body.date || String(new Date().getFullYear()),
      source: body.source || "粉丝投稿",
      authorId: body.authorId || author.id,
      authorName: body.authorName || author.name,
      authorAvatar: body.authorAvatar || author.avatar,
      ratio: body.ratio || "9:16",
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

  {
    const m = route.match(/^\/api\/videos\/([^/]+)\/like$/);
    if (m && req.method === "POST") {
      const video = db.videos.find((v) => v.id === m[1]);
      if (!video) return json(404, { message: "视频不存在" });
      const user = currentUser(req) || { id: "guest" };
      const key = `video:${m[1]}`;
      const users = db.likes[key] || [];
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      db.likes[key] = users;
      video.likes = Math.max(0, users.length);
      await saveDb();
      return json(200, { liked: idx < 0, likes: video.likes });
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

  // ——— 小视频直传站内（原始二进制，≤5MB，Netlify 请求体上限决定）———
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
    if (bytes.length > MAX_VIDEO_UPLOAD) {
      return json(400, {
        message: "这条视频超过 4.5MB，站内放不下：剪到 15 秒左右再传，或者贴外链",
        tooLarge: true,
        maxBytes: MAX_VIDEO_UPLOAD,
      });
    }
    const ext = ct.includes("webm") ? "webm" : ct.includes("quicktime") ? "mov" : "mp4";
    const fileName = `${uid()}.${ext}`;
    await store.set(`uploads/${fileName}`, Buffer.from(bytes).toString("base64"));
    return json(200, { url: "/uploads/" + fileName, size: bytes.length });
  }

  // ——— 上传（Blob 存 base64，单文件 5MB 上限）———
  if (route === "/api/upload" && req.method === "POST") {
    const body = await readBody(req);
    const match = String(body.dataUrl || "").match(/^data:([^;]+);base64,(.*)$/);
    if (!match) return json(400, { message: "文件格式不正确" });
    const mime = match[1];
    const b64 = match[2];
    if (b64.length * 0.75 > MAX_UPLOAD) return json(400, { message: "文件太大，请控制在 5MB 以内" });
    const ext = mime.includes("mp4") ? "mp4" : mime.includes("webm") ? "webm" : mime.includes("png") ? "png" : mime.includes("webp") ? "webp" : "jpg";
    const fileName = `${uid()}.${ext}`;
    await store.set(`uploads/${fileName}`, b64);
    return json(200, { url: "/uploads/" + fileName, mime });
  }

  if (route.startsWith("/uploads/") && req.method === "GET") {
    const name = route.slice("/uploads/".length).split("/").pop() || "";
    const b64 = await store.get(`uploads/${name}`);
    if (!b64) return json(404, { message: "文件不存在" });
    const ext = (name.split(".").pop() || "").toLowerCase();
    const bin = atob(typeof b64 === "string" ? b64 : "");
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    return new Response(bytes, {
      headers: { ...CORS, "Content-Type": MIME[ext] || "application/octet-stream" },
    });
  }

  // ——— 数据迁移 ———

  // ——— 内测问卷 ———
  if (route === "/api/survey" && req.method === "POST") {
    const body = await readBody(req);
    const code = String(body.code || "").replace(/\s+/g, "").toUpperCase();
    if (!code) return json(400, { message: "请填内测邀请码" });
    const slot = db.invites.find((i) => i.code === code);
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

  if (route === "/admin/import" && req.method === "POST") {
    if (db.users.length > 0 || db.invites.length > 0) return json(409, { message: "库里已有数据，拒绝覆盖" });
    const body = await readBody(req);
    if (!body || !Array.isArray(body.users)) return json(400, { message: "数据格式不对" });
    db = Object.assign(structuredClone(EMPTY), body);
    await saveDb();
    return json(200, { ok: true, users: db.users.length, posts: db.posts.length, invites: db.invites.length });
  }

  if (route === "/health") {
    return json(200, { ok: true, users: db.users.length, posts: db.posts.length, videos: db.videos.length });
  }

  if (route === "/" || route === "/api") {
    return json(200, { ok: true, service: "Hi, Swifties API", inviteFree: INVITE_FREE });
  }

  return json(404, { message: "接口不存在" });
}
