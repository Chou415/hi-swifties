'use strict';

// Hi, Swifties Web 缓存层
// Flutter 3.50 自带的 SW 装上就把自己注销了，等于每次打开都重新下 7 MB 引擎。
// 这里自己管缓存：引擎/字体走 cache-first，入口 JS 走 network-first（保证能更新）。
// 每次发版把 VERSION 改掉，旧缓存会在 activate 时清掉。

const VERSION = '2.9.13-web1';
const CACHE = 'hi-swifties-' + VERSION;
const ENGINE = [
  'canvaskit/canvaskit.js',
  'canvaskit/canvaskit.wasm',
  'assets/FontManifest.json',
];
const NETWORK_FIRST = ['main.dart.js', 'index.html', 'version.json', 'manifest.json'];

self.addEventListener('install', (event) => {
  self.skipWaiting();
  event.waitUntil(
    caches.open(CACHE).then((cache) =>
      Promise.all(
        ENGINE.map((u) =>
          fetch(u, { cache: 'reload' })
            .then((r) => (r.ok ? cache.put(u, r.clone()) : null))
            .catch(() => null)
        )
      )
    )
  );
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

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  // 后端接口与上传一律不拦
  if (url.pathname.startsWith('/api/') || url.pathname.startsWith('/uploads/')) return;

  if (isMatch(url, ENGINE)) {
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
