// Hi, Swifties 后端（零依赖 Node HTTP + JSON 文件数据库）
//
// 特点：
// - 账号、帖子、视频、评论、关注、通知全部落盘，重启不丢
// - 密码加盐 SHA-256，token 独立随机，不用邮箱冒充凭证
// - 视频投稿保留画幅/画质/倍速/水印/字幕等编辑参数
// - 关注会生成通知；被关注者发作品会推给粉丝
//
// 启动：node index.js（默认 8787，可用 PORT 覆盖）
'use strict';

const http = require('http');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const paymentRoutes = require('./payment/routes');

const ROOT = path.join(__dirname, '..');
const WEB_ROOT = path.join(ROOT, 'build', 'web');
const DATA_DIR = path.join(__dirname, 'data');
const DB_FILE = path.join(DATA_DIR, 'db.json');
const UPLOAD_DIR = path.join(DATA_DIR, 'uploads');
const PORT = Number(process.env.PORT || 8787);

[DATA_DIR, UPLOAD_DIR].forEach((dir) => fs.mkdirSync(dir, { recursive: true }));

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
  paymentOrders: [],
  paymentNotifyEvents: [],
  paymentRefunds: [],
  paymentGrants: [],
};
let db = JSON.parse(JSON.stringify(EMPTY));
if (fs.existsSync(DB_FILE)) {
  try {
    db = Object.assign(JSON.parse(JSON.stringify(EMPTY)), JSON.parse(fs.readFileSync(DB_FILE, 'utf8')));
  } catch (e) {
    console.error('[db] 读取失败，使用空库：', e.message);
  }
}

let saveTimer = null;
function saveDb() {
  // 合并 1 秒内的写入，避免高频请求反复刷盘
  if (saveTimer) return;
  saveTimer = setTimeout(() => {
    saveTimer = null;
    try {
      const tmp = DB_FILE + '.tmp';
      fs.writeFileSync(tmp, JSON.stringify(db, null, 2));
      fs.renameSync(tmp, DB_FILE);
    } catch (e) {
      console.error('[db] 写盘失败：', e.message);
    }
  }, 400);
}

function uid() {
  return crypto.randomUUID();
}

function hashPassword(password, salt) {
  return crypto.createHash('sha256').update(salt + password).digest('hex');
}

function publicUser(u) {
  if (!u) return null;
  return {
    id: u.id,
    email: u.email,
    nickname: u.nickname,
    bio: u.bio || '',
    avatar: u.avatar || '',
    createdAt: u.createdAt,
  };
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Allow-Methods': 'GET,POST,PATCH,DELETE,OPTIONS',
    'Cache-Control': 'no-store',
  });
  res.end(body);
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > 30 * 1024 * 1024) {
        reject(new Error('请求体过大'));
        req.destroy();
        return;
      }
      chunks.push(c);
    });
    req.on('end', () => {
      const raw = Buffer.concat(chunks).toString('utf8');
      if (!raw) return resolve({});
      try {
        resolve(JSON.parse(raw));
      } catch (e) {
        reject(new Error('JSON 解析失败'));
      }
    });
    req.on('error', reject);
  });
}

function currentUser(req) {
  const auth = req.headers.authorization || '';
  const token = auth.replace(/^Bearer\s+/i, '').trim();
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
  saveDb();
}

function authorOf(req) {
  const user = currentUser(req);
  return user
    ? { id: user.id, name: user.nickname, avatar: user.avatar || '' }
    : { id: 'guest', name: 'Swifties', avatar: '' };
}

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.png': 'image/png',
  '.jpg': 'image/jpeg',
  '.jpeg': 'image/jpeg',
  '.svg': 'image/svg+xml',
  '.ico': 'image/x-icon',
  '.webp': 'image/webp',
  '.mp4': 'video/mp4',
  '.webm': 'video/webm',
  '.wasm': 'application/wasm',
  '.ttf': 'font/ttf',
  '.otf': 'font/otf',
  '.map': 'application/json',
};

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const route = url.pathname.replace(/\/+$/, '') || '/';

  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET,POST,PATCH,DELETE,OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization',
      'Access-Control-Max-Age': '86400',
    });
    return res.end();
  }

  try {
    // ——— 支付宝支付（APP 收款）———
    // 通知地址必须按表单解析，不能走 JSON body，因此放在最前面处理
    const handled = await paymentRoutes.handle(
      { db, saveDb, currentUser },
      req,
      res,
      route,
      url,
    );
    if (handled) return;

    // ——— 账号 ———
    if (route === '/auth/register' && req.method === 'POST') {
      const body = await readBody(req);
      const email = String(body.email || '').trim().toLowerCase();
      const nickname = String(body.nickname || '').trim();
      const password = String(body.password || '');
      if (!email || !nickname || !password) return sendJson(res, 400, { message: '请填写完整注册信息' });
      if (password.length < 6) return sendJson(res, 400, { message: '密码至少 6 位' });
      if (db.users.some((u) => u.email === email)) return sendJson(res, 409, { message: '邮箱已注册' });

      // ——— 内测邀请码 ———
      // 一码一人，用过即失效。老账号登录不走这里，不受影响。
      // 需要临时放开时启动加环境变量 INVITE_FREE=1
      const inviteFree = process.env.INVITE_FREE === '1';
      let slot = null;
      if (!inviteFree) {
        const inviteCode = String(body.inviteCode || body.code || '')
          .replace(/\s+/g, '')
          .toUpperCase();
        if (!inviteCode) return sendJson(res, 400, { message: '还需要内测邀请码' });
        slot = db.invites.find((i) => i.code === inviteCode);
        if (!slot) return sendJson(res, 400, { message: '邀请码不正确，请核对后重输' });
        if (slot.usedBy) return sendJson(res, 400, { message: '这个邀请码已经被用过了' });
      }

      const salt = crypto.randomBytes(8).toString('hex');
      const user = {
        id: uid(),
        email,
        nickname,
        salt,
        passwordHash: hashPassword(password, salt),
        token: crypto.randomBytes(24).toString('hex'),
        bio: '',
        avatar: '',
        createdAt: new Date().toISOString(),
        inviteCode: slot ? slot.code : null,
      };
      if (slot) {
        slot.usedBy = user.id;
        slot.usedAt = new Date().toISOString();
      }
      db.users.push(user);
      saveDb();
      return sendJson(res, 200, { token: user.token, user: publicUser(user) });
    }

    if (route === '/auth/login' && req.method === 'POST') {
      const body = await readBody(req);
      const email = String(body.email || '').trim().toLowerCase();
      const password = String(body.password || '');
      const user = db.users.find((u) => u.email === email);
      if (!user || hashPassword(password, user.salt) !== user.passwordHash) {
        return sendJson(res, 401, { message: '邮箱或密码不正确' });
      }
      if (!user.token) user.token = crypto.randomBytes(24).toString('hex');
      saveDb();
      return sendJson(res, 200, { token: user.token, user: publicUser(user) });
    }

    if (route === '/auth/me' && req.method === 'GET') {
      const user = currentUser(req);
      if (!user) return sendJson(res, 401, { message: '登录已过期' });
      return sendJson(res, 200, { user: publicUser(user) });
    }

    if (route === '/auth/logout' && req.method === 'POST') {
      const user = currentUser(req);
      if (user) {
        user.token = null;
        saveDb();
      }
      return sendJson(res, 200, { ok: true });
    }

    // ——— 内测名额（只报数量，不返回码本身）———
    if (route === '/api/invites/status' && req.method === 'GET') {
      const stat = (g) => {
        const list = db.invites.filter((i) => i.group === g);
        const used = list.filter((i) => i.usedBy).length;
        return { total: list.length, used, left: list.length - used };
      };
      return sendJson(res, 200, { android: stat('android'), ios: stat('ios') });
    }

    // ——— 帖子 ———
    if (route === '/api/posts' && req.method === 'GET') {
      const limit = Number(url.searchParams.get('limit') || 50);
      return sendJson(res, 200, { items: db.posts.slice(0, limit) });
    }

    if (route === '/api/posts' && req.method === 'POST') {
      const body = await readBody(req);
      const author = authorOf(req);
      const post = {
        id: uid(),
        authorId: author.id,
        authorName: body.authorName || author.name,
        authorAvatar: body.authorAvatar || author.avatar,
        content: String(body.content || ''),
        images: Array.isArray(body.images) ? body.images : [],
        tag: body.tag || null,
        time: '刚刚',
        likes: 0,
        comments: 0,
        bookmarks: 0,
        createdAt: new Date().toISOString(),
      };
      if (!post.content.trim()) return sendJson(res, 400, { message: '正文不能为空' });
      db.posts.unshift(post);
      saveDb();
      return sendJson(res, 200, post);
    }

    {
      const m = route.match(/^\/api\/posts\/([^/]+)\/(like|bookmark)$/);
      if (m && req.method === 'POST') {
        const [, postId, action] = m;
        const post = db.posts.find((p) => p.id === postId);
        if (!post) return sendJson(res, 404, { message: '帖子不存在' });
        const map = action === 'like' ? db.likes : db.bookmarks;
        const user = currentUser(req) || { id: 'guest' };
        const key = `${action}:${postId}`;
        const users = map[key] || [];
        const idx = users.indexOf(user.id);
        if (idx >= 0) users.splice(idx, 1);
        else users.push(user.id);
        map[key] = users;
        if (action === 'like') post.likes = Math.max(0, (post.likes || 0) + (idx >= 0 ? -1 : 1));
        else post.bookmarks = Math.max(0, (post.bookmarks || 0) + (idx >= 0 ? -1 : 1));
        saveDb();
        return sendJson(res, 200, post);
      }
    }

    // ——— 评论 ———
    {
      const m = route.match(/^\/api\/posts\/([^/]+)\/comments$/);
      if (m && req.method === 'GET') {
        const list = db.comments.filter((c) => c.postId === m[1]);
        return sendJson(res, 200, { items: list });
      }
      if (m && req.method === 'POST') {
        const body = await readBody(req);
        const author = authorOf(req);
        const comment = {
          id: uid(),
          postId: m[1],
          authorId: author.id,
          authorName: body.authorName || author.name,
          content: String(body.content || ''),
          images: Array.isArray(body.images) ? body.images : [],
          parentId: body.parentId || null,
          replyTo: body.replyTo || null,
          time: '刚刚',
          likes: 0,
          createdAt: new Date().toISOString(),
        };
        if (!comment.content.trim()) return sendJson(res, 400, { message: '评论不能为空' });
        db.comments.unshift(comment);
        const post = db.posts.find((p) => p.id === m[1]);
        if (post) post.comments = (post.comments || 0) + 1;
        saveDb();
        return sendJson(res, 200, comment);
      }
    }

    {
      const m = route.match(/^\/api\/comments\/([^/]+)\/like$/);
      if (m && req.method === 'POST') {
        const comment = db.comments.find((c) => c.id === m[1]);
        if (!comment) return sendJson(res, 404, { message: '评论不存在' });
        const user = currentUser(req) || { id: 'guest' };
        const key = `clike:${m[1]}`;
        const users = db.likes[key] || [];
        const idx = users.indexOf(user.id);
        if (idx >= 0) users.splice(idx, 1);
        else users.push(user.id);
        db.likes[key] = users;
        comment.likes = Math.max(0, (comment.likes || 0) + (idx >= 0 ? -1 : 1));
        saveDb();
        return sendJson(res, 200, comment);
      }
    }

    // ——— 视频 ———
    if (route === '/api/videos' && req.method === 'GET') {
      const limit = Number(url.searchParams.get('limit') || 200);
      const viewer = currentUser(req);
      const items = db.videos.slice(0, limit).map((v) => {
        const likedUsers = db.likes[`video:${v.id}`] || [];
        return Object.assign({}, v, {
          liked: viewer ? likedUsers.includes(viewer.id) : false,
        });
      });
      return sendJson(res, 200, { items });
    }

    if (route === '/api/videos' && req.method === 'POST') {
      const body = await readBody(req);
      const author = authorOf(req);
      const video = {
        id: uid(),
        title: String(body.title || '').trim(),
        description: String(body.description || '').trim(),
        type: body.type || 'mv',
        coverAsset: body.coverAsset || '',
        url: body.url || '',
        duration: body.duration || '--:--',
        date: body.date || String(new Date().getFullYear()),
        source: body.source || '粉丝投稿',
        authorId: body.authorId || author.id,
        authorName: body.authorName || author.name,
        authorAvatar: body.authorAvatar || author.avatar,
        ratio: body.ratio || '9:16',
        quality: body.quality || '1080p',
        speed: Number(body.speed || 1),
        watermarkText: body.watermarkText || '',
        watermarkPosition: body.watermarkPosition || 'bottomLeft',
        watermarkOpacity: Number(body.watermarkOpacity || 0.65),
        watermarkSize: Number(body.watermarkSize || 14),
        subtitles: Array.isArray(body.subtitles) ? body.subtitles : [],
        likes: 0,
        plays: 0,
        commentCount: 0,
        createdAt: new Date().toISOString(),
      };
      if (!video.title) return sendJson(res, 400, { message: '请填写标题' });
      db.videos.unshift(video);

      // 推送给粉丝
      const fans = db.follows.filter((f) => f.followingId === video.authorId);
      fans.forEach((f) => {
        pushNotification(f.followerId, 'new_video', `${video.authorName} 发布了新视频：${video.title}`, { videoId: video.id });
      });

      saveDb();
      return sendJson(res, 200, video);
    }

    {
      const m = route.match(/^\/api\/videos\/([^/]+)\/like$/);
      if (m && req.method === 'POST') {
        const video = db.videos.find((v) => v.id === m[1]);
        if (!video) return sendJson(res, 404, { message: '视频不存在' });
        const user = currentUser(req) || { id: 'guest' };
        const key = `video:${m[1]}`;
        const users = db.likes[key] || [];
        const idx = users.indexOf(user.id);
        if (idx >= 0) users.splice(idx, 1);
        else users.push(user.id);
        db.likes[key] = users;
        video.likes = Math.max(0, users.length);
        saveDb();
        return sendJson(res, 200, { liked: idx < 0, likes: video.likes });
      }
    }

    // ——— 关注 ———
    if (route === '/api/follows' && req.method === 'GET') {
      const user = currentUser(req);
      if (!user) return sendJson(res, 200, { following: [], followers: [] });
      const following = db.follows
        .filter((f) => f.followerId === user.id)
        .map((f) => {
          const target = db.users.find((u) => u.id === f.followingId);
          return {
            authorId: f.followingId,
            authorName: (target && target.nickname) || f.followingName || 'Swifties',
            time: f.time,
          };
        });
      const followers = db.follows
        .filter((f) => f.followingId === user.id)
        .map((f) => {
          const src = db.users.find((u) => u.id === f.followerId);
          return {
            authorId: f.followerId,
            authorName: (src && src.nickname) || 'Swifties',
            time: f.time,
          };
        });
      return sendJson(res, 200, { following, followers });
    }

    if (route === '/api/follows' && req.method === 'POST') {
      const body = await readBody(req);
      const user = currentUser(req) || { id: 'guest', nickname: 'Swifties' };
      const authorId = String(body.authorId || '');
      const authorName = String(body.authorName || '');
      const following = body.following !== false;

      const idx = db.follows.findIndex(
        (f) => f.followerId === user.id && (f.followingId === authorId || f.followingName === authorName),
      );

      if (!following) {
        if (idx >= 0) db.follows.splice(idx, 1);
        saveDb();
        return sendJson(res, 200, { following: false });
      }

      if (idx < 0) {
        db.follows.push({
          id: uid(),
          followerId: user.id,
          followingId: authorId,
          followingName: authorName,
          time: '刚刚',
        });
        pushNotification(authorId, 'new_follower', `${user.nickname || '有人'} 关注了你`, { followerId: user.id });
        saveDb();
      }
      return sendJson(res, 200, { following: true });
    }

    // ——— 通知 ———
    if (route === '/api/notifications' && req.method === 'GET') {
      const user = currentUser(req);
      if (!user) return sendJson(res, 200, { items: [] });
      return sendJson(res, 200, { items: db.notifications.filter((n) => n.userId === user.id) });
    }

    if (route === '/api/notifications/read' && req.method === 'POST') {
      const user = currentUser(req);
      if (user) {
        db.notifications.filter((n) => n.userId === user.id).forEach((n) => (n.read = true));
        saveDb();
      }
      return sendJson(res, 200, { ok: true });
    }

    // ——— 资讯 ———
    if (route === '/api/news' && req.method === 'GET') {
      return sendJson(res, 200, { items: db.news.slice(0, Number(url.searchParams.get('limit') || 50)) });
    }
    if (route === '/api/news' && req.method === 'POST') {
      const body = await readBody(req);
      const item = Object.assign({ id: uid(), createdAt: new Date().toISOString() }, body);
      db.news.unshift(item);
      saveDb();
      return sendJson(res, 200, item);
    }
    {
      const m = route.match(/^\/api\/news\/([^/]+)$/);
      if (m && req.method === 'DELETE') {
        const i = db.news.findIndex((n) => n.id === m[1]);
        if (i >= 0) db.news.splice(i, 1);
        saveDb();
        return sendJson(res, 200, { ok: true });
      }
    }

    // ——— 上传 ———
    if (route === '/api/upload' && req.method === 'POST') {
      const body = await readBody(req);
      const match = String(body.dataUrl || '').match(/^data:([^;]+);base64,(.*)$/);
      if (!match) return sendJson(res, 400, { message: '文件格式不正确' });
      const mime = match[1];
      const ext = mime.includes('mp4') ? 'mp4' : mime.includes('webm') ? 'webm' : mime.includes('png') ? 'png' : 'jpg';
      const buffer = Buffer.from(match[2], 'base64');
      const fileName = `${uid()}.${ext}`;
      fs.writeFileSync(path.join(UPLOAD_DIR, fileName), buffer);
      return sendJson(res, 200, { url: '/uploads/' + fileName, mime });
    }

    if (route.startsWith('/uploads/') && req.method === 'GET') {
      const filePath = path.join(UPLOAD_DIR, path.basename(route));
      if (!fs.existsSync(filePath)) return sendJson(res, 404, { message: '文件不存在' });
      const ext = path.extname(filePath).toLowerCase();
      res.writeHead(200, {
        'Content-Type': MIME[ext] || 'application/octet-stream',
        'Access-Control-Allow-Origin': '*',
      });
      return fs.createReadStream(filePath).pipe(res);
    }

    if (route === '/health') {
      return sendJson(res, 200, {
        ok: true,
        users: db.users.length,
        posts: db.posts.length,
        videos: db.videos.length,
      });
    }

    // ——— 静态托管 Flutter Web（可选） ———
    if (fs.existsSync(WEB_ROOT)) {
      const rel = decodeURIComponent(route === '/' ? '/index.html' : route);
      let filePath = path.join(WEB_ROOT, rel);
      if (!filePath.startsWith(WEB_ROOT)) return sendJson(res, 403, { message: '禁止访问' });
      if (!fs.existsSync(filePath) || fs.statSync(filePath).isDirectory()) {
        // SPA 回退
        filePath = path.join(WEB_ROOT, 'index.html');
      }
      const ext = path.extname(filePath).toLowerCase();
      res.writeHead(200, {
        'Content-Type': MIME[ext] || 'application/octet-stream',
        'Access-Control-Allow-Origin': '*',
      });
      return fs.createReadStream(filePath).pipe(res);
    }

    return sendJson(res, 404, { message: '接口不存在' });
  } catch (e) {
    console.error('[error]', e);
    return sendJson(res, 500, { message: e.message || '服务器错误' });
  }
});

server.listen(PORT, () => {
  console.log(`Hi, Swifties server → http://127.0.0.1:${PORT}`);
  console.log(`数据库：${DB_FILE}`);
  // 未决订单补偿：启动先扫一次，之后每分钟一次主动查单
  const sweep = () => paymentRoutes.sweepPending(db, saveDb).catch((error) => {
    console.error('[pay] 未决订单扫描失败：', error.message);
  });
  sweep();
  setInterval(sweep, 60 * 1000);
});
