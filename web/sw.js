'use strict';

// Hi, Swifties Web 缓存层
// Flutter 3.50 自带的 SW 装上就把自己注销了，等于每次打开都重新下 7 MB 引擎。
// 这里自己管缓存：引擎/字体走 cache-first，入口 JS 走 network-first（保证能更新）。
// 每次发版把 VERSION 改掉，旧缓存会在 activate 时清掉。

const VERSION = '2.9.39-web10';
// 这两类第一次取到就落盘，之后 cache-first
const ENGINE = []; // 引擎不再由 SW 长期占用，交给浏览器 HTTP 缓存（immutable），避免旧引擎卡住新包
const CACHE = 'hi-swifties-' + VERSION;
const NETWORK_FIRST = ['main.dart.js', 'index.html', 'flutter_bootstrap.js', 'version.json', 'manifest.json'];

// 安装阶段只接管，不预下载：首次打开本来就要取 wasm，预下载等于把 2.7MB 传两遍。
self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys.filter((k) => k.startsWith('hi-swifties-') && k !== CACHE).map((k) => caches.delete(k))
        )
      )
      .then(() => self.clients.claim())
  );
});

const isMatch = (url, list) => list.some((u) => url.pathname.endsWith('/' + u) || url.pathname === '/' + u);
const isEngine = (url) => url.pathname.includes('/canvaskit/') || url.pathname.includes('/fonts/');

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  // 后端接口与上传一律不拦
  if (url.pathname.startsWith('/api/') || url.pathname.startsWith('/uploads/')) return;

  if (isEngine(url)) {
    event.respondWith(
      caches.match(req).then(
        (hit) =>
          hit ||
          fetch(req)
            .then((res) => {
              if (res.ok) {
                const copy = res.clone();
                caches.open(CACHE).then((c) => c.put(req, copy));
              }
              return res;
            })
            .catch(() => hit || new Response('', { status: 504 }))
      )
    );
    return;
  }

  if (isMatch(url, NETWORK_FIRST)) {
    event.respondWith(
      fetch(req)
        .then((res) => {
          if (res.ok) {
            const copy = res.clone();
            caches.open(CACHE).then((c) => c.put(req, copy));
          }
          return res;
        })
        .catch(() => caches.match(req).then((hit) => hit || new Response('', { status: 504 })))
    );
  }
});
