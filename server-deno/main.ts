// Hi, Swifties 后端 · Deno Deploy 版
//
// 和 server/index.js 接口完全一致，只是把存储从 db.json 换成 Deno KV，
// 这样部署在 Deno Deploy 上重启、休眠都不会丢数据，也不需要任何服务器。
//
// 本地跑：deno run --allow-net --allow-env --allow-read --allow-write main.ts
// 部署：仓库 → Deno Deploy 连接 GitHub，entrypoint 填 server-deno/main.ts

const kv = await Deno.openKv(Deno.env.get("DENO_KV_PATH") || undefined);
const PORT = Number(Deno.env.get("PORT") || 8787);
const INVITE_FREE = Deno.env.get("INVITE_FREE") === "1";

type DB = {
  users: any[];
  posts: any[];
  videos: any[];
  comments: any[];
  follows: any[];
  notifications: any[];
  news: any[];
  likes: Record<string, string[]>;
  bookmarks: Record<string, string[]>;
  invites: any[];
};

const EMPTY: DB = {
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
};

let db: DB = structuredClone(EMPTY);
const stored = await kv.get<DB>(["db"]);
if (stored.value) db = Object.assign(structuredClone(EMPTY), stored.value);

async function saveDb() {
  await kv.set(["db"], db);
}

function uid() {
  return crypto.randomUUID();
}

async function hashPassword(password: string, salt: string) {
  const data = new TextEncoder().encode(salt + password);
  const buf = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(buf)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function publicUser(u: any) {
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

function sendJson(status: number, payload: unknown) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { ...CORS, "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store" },
  });
}

async function readBody(req: Request) {
  const raw = await req.text();
  if (!raw) return {};
  try {
    return JSON.parse(raw);
  } catch {
    throw new Error("JSON 解析失败");
  }
}

function currentUser(req: Request) {
  const auth = req.headers.get("authorization") || "";
  const token = auth.replace(/^Bearer\s+/i, "").trim();
  if (!token) return null;
  return db.users.find((u) => u.token && u.token === token) || null;
}

function pushNotification(toUserId: string, type: string, text: string, payload?: unknown) {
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

function authorOf(req: Request) {
  const user = currentUser(req);
  return user
    ? { id: user.id, name: user.nickname, avatar: user.avatar || "" }
    : { id: "guest", name: "Swifties", avatar: "" };
}

const MIME: Record<string, string> = {
  ".png": "image/png",
  ".jpg": "image/jpeg",
  ".jpeg": "image/jpeg",
  ".webp": "image/webp",
  ".mp4": "video/mp4",
  ".webm": "video/webm",
  ".gif": "image/gif",
};

// —— 上传文件分片存 KV（Deno KV 单值上限 64KB）——
const CHUNK = 60000;

async function putUpload(name: string, bytes: Uint8Array, mime: string) {
  const chunks = Math.ceil(bytes.length / CHUNK) || 1;
  for (let i = 0; i < chunks; i++) {
    await kv.set(["up", name, i], bytes.subarray(i * CHUNK, (i + 1) * CHUNK));
  }
  await kv.set(["upmeta", name], { chunks, mime, size: bytes.length });
}

async function getUpload(name: string) {
  const meta = (await kv.get<{ chunks: number; mime: string }>(["upmeta", name])).value;
  if (!meta) return null;
  const parts: Uint8Array[] = [];
  for (let i = 0; i < meta.chunks; i++) {
    const c = (await kv.get<Uint8Array>(["up", name, i])).value;
    if (!c) return null;
    parts.push(c);
  }
  const total = parts.reduce((n, p) => n + p.length, 0);
  const out = new Uint8Array(total);
  let at = 0;
  for (const p of parts) {
    out.set(p, at);
    at += p.length;
  }
  return { bytes: out, mime: meta.mime };
}

async function handle(req: Request): Promise<Response> {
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
    if (!email || !nickname || !password) return sendJson(400, { message: "请填写完整注册信息" });
    if (password.length < 6) return sendJson(400, { message: "密码至少 6 位" });
    if (db.users.some((u) => u.email === email)) return sendJson(409, { message: "邮箱已注册" });

    // 内测邀请码：一码一人，用过即失效
    let slot: any = null;
    if (!INVITE_FREE) {
      const inviteCode = String(body.inviteCode || body.code || "").replace(/\s+/g, "").toUpperCase();
      if (!inviteCode) return sendJson(400, { message: "还需要内测邀请码" });
      slot = db.invites.find((i) => i.code === inviteCode);
      if (!slot) return sendJson(400, { message: "邀请码不正确，请核对后重输" });
      if (slot.usedBy) return sendJson(400, { message: "这个邀请码已经被用过了" });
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
    if (slot) {
      slot.usedBy = user.id;
      slot.usedAt = new Date().toISOString();
    }
    db.users.push(user);
    await saveDb();
    return sendJson(200, { token: user.token, user: publicUser(user) });
  }

  if (route === "/auth/login" && req.method === "POST") {
    const body = await readBody(req);
    const email = String(body.email || "").trim().toLowerCase();
    const password = String(body.password || "");
    const user = db.users.find((u) => u.email === email);
    if (!user || (await hashPassword(password, user.salt)) !== user.passwordHash) {
      return sendJson(401, { message: "邮箱或密码不正确" });
    }
    if (!user.token) user.token = crypto.randomUUID().replace(/-/g, "");
    await saveDb();
    return sendJson(200, { token: user.token, user: publicUser(user) });
  }

  if (route === "/auth/me" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return sendJson(401, { message: "登录已过期" });
    return sendJson(200, { user: publicUser(user) });
  }

  if (route === "/auth/logout" && req.method === "POST") {
    const user = currentUser(req);
    if (user) {
      user.token = null;
      await saveDb();
    }
    return sendJson(200, { ok: true });
  }

  // ——— 内测名额 ———
  if (route === "/api/invites/status" && req.method === "GET") {
    const stat = (g: string) => {
      const list = db.invites.filter((i) => i.group === g);
      const used = list.filter((i) => i.usedBy).length;
      return { total: list.length, used, left: list.length - used };
    };
    return sendJson(200, { android: stat("android"), ios: stat("ios") });
  }

  // ——— 帖子 ———
  if (route === "/api/posts" && req.method === "GET") {
    const limit = Number(url.searchParams.get("limit") || 50);
    return sendJson(200, { items: db.posts.slice(0, limit) });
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
    if (!post.content.trim()) return sendJson(400, { message: "正文不能为空" });
    db.posts.unshift(post);
    await saveDb();
    return sendJson(200, post);
  }

  {
    const m = route.match(/^\/api\/posts\/([^/]+)\/(like|bookmark)$/);
    if (m && req.method === "POST") {
      const [, postId, action] = m;
      const post = db.posts.find((p) => p.id === postId);
      if (!post) return sendJson(404, { message: "帖子不存在" });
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
      return sendJson(200, post);
    }
  }

  // ——— 评论 ———
  {
    const m = route.match(/^\/api\/posts\/([^/]+)\/comments$/);
    if (m && req.method === "GET") {
      return sendJson(200, { items: db.comments.filter((c) => c.postId === m[1]) });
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
      if (!comment.content.trim()) return sendJson(400, { message: "评论不能为空" });
      db.comments.unshift(comment);
      const post = db.posts.find((p) => p.id === m[1]);
      if (post) post.comments = (post.comments || 0) + 1;
      await saveDb();
      return sendJson(200, comment);
    }
  }

  {
    const m = route.match(/^\/api\/comments\/([^/]+)\/like$/);
    if (m && req.method === "POST") {
      const comment = db.comments.find((c) => c.id === m[1]);
      if (!comment) return sendJson(404, { message: "评论不存在" });
      const user = currentUser(req) || { id: "guest" };
      const key = `clike:${m[1]}`;
      const users = db.likes[key] || [];
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      db.likes[key] = users;
      comment.likes = Math.max(0, (comment.likes || 0) + (idx >= 0 ? -1 : 1));
      await saveDb();
      return sendJson(200, comment);
    }
  }

  // ——— 视频 ———
  if (route === "/api/videos" && req.method === "GET") {
    const limit = Number(url.searchParams.get("limit") || 200);
    const viewer = currentUser(req);
    const items = db.videos.slice(0, limit).map((v) => {
      const likedUsers = db.likes[`video:${v.id}`] || [];
      return Object.assign({}, v, { liked: viewer ? likedUsers.includes(viewer.id) : false });
    });
    return sendJson(200, { items });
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
    if (!video.title) return sendJson(400, { message: "请填写标题" });
    db.videos.unshift(video);
    db.follows
      .filter((f) => f.followingId === video.authorId)
      .forEach((f) =>
        pushNotification(f.followerId, "new_video", `${video.authorName} 发布了新视频：${video.title}`, {
          videoId: video.id,
        }),
      );
    await saveDb();
    return sendJson(200, video);
  }

  {
    const m = route.match(/^\/api\/videos\/([^/]+)\/like$/);
    if (m && req.method === "POST") {
      const video = db.videos.find((v) => v.id === m[1]);
      if (!video) return sendJson(404, { message: "视频不存在" });
      const user = currentUser(req) || { id: "guest" };
      const key = `video:${m[1]}`;
      const users = db.likes[key] || [];
      const idx = users.indexOf(user.id);
      if (idx >= 0) users.splice(idx, 1);
      else users.push(user.id);
      db.likes[key] = users;
      video.likes = Math.max(0, users.length);
      await saveDb();
      return sendJson(200, { liked: idx < 0, likes: video.likes });
    }
  }

  // ——— 关注 ———
  if (route === "/api/follows" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return sendJson(200, { following: [], followers: [] });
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
    return sendJson(200, { following, followers });
  }

  if (route === "/api/follows" && req.method === "POST") {
    const body = await readBody(req);
    const user = currentUser(req) || { id: "guest", nickname: "Swifties" };
    const authorId = String(body.authorId || "");
    const authorName = String(body.authorName || "");
    const following = body.following !== false;
    const idx = db.follows.findIndex(
      (f: any) => f.followerId === user.id && (f.followingId === authorId || f.followingName === authorName),
    );
    if (!following) {
      if (idx >= 0) db.follows.splice(idx, 1);
      await saveDb();
      return sendJson(200, { following: false });
    }
    if (idx < 0) {
      db.follows.push({ id: uid(), followerId: user.id, followingId: authorId, followingName: authorName, time: "刚刚" });
      pushNotification(authorId, "new_follower", `${user.nickname || "有人"} 关注了你`, { followerId: user.id });
      await saveDb();
    }
    return sendJson(200, { following: true });
  }

  // ——— 通知 ———
  if (route === "/api/notifications" && req.method === "GET") {
    const user = currentUser(req);
    if (!user) return sendJson(200, { items: [] });
    return sendJson(200, { items: db.notifications.filter((n) => n.userId === user.id) });
  }

  if (route === "/api/notifications/read" && req.method === "POST") {
    const user = currentUser(req);
    if (user) {
      db.notifications.filter((n) => n.userId === user.id).forEach((n) => (n.read = true));
      await saveDb();
    }
    return sendJson(200, { ok: true });
  }

  // ——— 资讯 ———
  if (route === "/api/news" && req.method === "GET") {
    return sendJson(200, { items: db.news.slice(0, Number(url.searchParams.get("limit") || 50)) });
  }
  if (route === "/api/news" && req.method === "POST") {
    const body = await readBody(req);
    const item = Object.assign({ id: uid(), createdAt: new Date().toISOString() }, body);
    db.news.unshift(item);
    await saveDb();
    return sendJson(200, item);
  }
  {
    const m = route.match(/^\/api\/news\/([^/]+)$/);
    if (m && req.method === "DELETE") {
      const i = db.news.findIndex((n) => n.id === m[1]);
      if (i >= 0) db.news.splice(i, 1);
      await saveDb();
      return sendJson(200, { ok: true });
    }
  }

  // ——— 上传 ———
  if (route === "/api/upload" && req.method === "POST") {
    const body = await readBody(req);
    const match = String(body.dataUrl || "").match(/^data:([^;]+);base64,(.*)$/);
    if (!match) return sendJson(400, { message: "文件格式不正确" });
    const mime = match[1];
    const ext = mime.includes("mp4") ? "mp4" : mime.includes("webm") ? "webm" : mime.includes("png") ? "png" : "jpg";
    const bin = atob(match[2]);
    const bytes = new Uint8Array(bin.length);
    for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
    const fileName = `${uid()}.${ext}`;
    await putUpload(fileName, bytes, mime);
    return sendJson(200, { url: "/uploads/" + fileName, mime });
  }

  if (route.startsWith("/uploads/") && req.method === "GET") {
    const name = route.slice("/uploads/".length).split("/").pop() || "";
    const found = await getUpload(name);
    if (!found) return sendJson(404, { message: "文件不存在" });
    const ext = "." + (name.split(".").pop() || "").toLowerCase();
    return new Response(found.bytes, {
      headers: { ...CORS, "Content-Type": MIME[ext] || found.mime || "application/octet-stream" },
    });
  }

  // ——— 首次数据迁移：空库时允许一次性导入（已有数据则拒绝）———
  if (route === "/admin/import" && req.method === "POST") {
    const forceKey = url.searchParams.get("key") || "";
    const adminKey = Deno.env.get("ADMIN_KEY") || "";
    const forced = !!adminKey && forceKey === adminKey;
    if (!forced && (db.users.length > 0 || db.invites.length > 0)) {
      return sendJson(409, { message: "库里已有数据，拒绝覆盖" });
    }
    const body = await readBody(req);
    if (!body || typeof body !== "object" || !Array.isArray(body.users)) {
      return sendJson(400, { message: "数据格式不对" });
    }
    db = Object.assign(structuredClone(EMPTY), body);
    await saveDb();
    return sendJson(200, {
      ok: true,
      users: db.users.length,
      posts: db.posts.length,
      invites: db.invites.length,
    });
  }

  if (route === "/health") {
    return sendJson(200, { ok: true, users: db.users.length, posts: db.posts.length, videos: db.videos.length });
  }

  if (route === "/") {
    return sendJson(200, { ok: true, service: "Hi, Swifties API", inviteFree: INVITE_FREE });
  }

  return sendJson(404, { message: "接口不存在" });
}

Deno.serve({ port: PORT }, async (req) => {
  try {
    return await handle(req);
  } catch (e) {
    console.error("[error]", e);
    return sendJson(500, { message: (e as Error).message || "服务器错误" });
  }
});
