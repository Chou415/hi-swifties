#!/usr/bin/env python3
"""Hi, Swifties 本地预览服务。

单端口把 Flutter Web 产物和 Node 后端合在一起：
  - 静态文件  → dist_web/
  - /health /auth/* /api/* /uploads/*  → 127.0.0.1:8787 反代

这样浏览器访问 http://127.0.0.1:8099 就是同源请求，不需要 CORS，
Dart 侧的 ApiConfig 会自动用 Uri.base.origin 作为后端地址。

用法：python3 tool/serve_local.py [port] [backend]
"""
import os
import sys
import urllib.error
import urllib.request
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.environ.get("WEB_ROOT") or os.path.abspath(os.path.join(HERE, "..", "dist_web"))
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8099
BACKEND = sys.argv[2] if len(sys.argv) > 2 else "http://127.0.0.1:8787"
PROXY_PREFIXES = ("/api/", "/auth/", "/uploads/")


class Handler(SimpleHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def __init__(self, *a, **kw):
        super().__init__(*a, directory=ROOT, **kw)

    def log_message(self, fmt, *args):
        sys.stderr.write("[web] %s\n" % (fmt % args))

    def _is_api(self):
        path = self.path.split("?")[0]
        return path == "/health" or path.startswith(PROXY_PREFIXES)

    def _proxy(self):
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        req = urllib.request.Request(BACKEND + self.path, data=body, method=self.command)
        for k, v in self.headers.items():
            if k.lower() in ("host", "content-length", "connection"):
                continue
            req.add_header(k, v)
        try:
            with urllib.request.urlopen(req, timeout=120) as res:
                data = res.read()
                self.send_response(res.status)
                for k, v in res.getheaders():
                    if k.lower() in ("transfer-encoding", "connection", "content-length"):
                        continue
                    self.send_header(k, v)
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                if self.command != "HEAD":
                    self.wfile.write(data)
        except urllib.error.HTTPError as e:
            data = e.read()
            self.send_response(e.code)
            for k, v in e.headers.items():
                if k.lower() in ("transfer-encoding", "connection", "content-length"):
                    continue
                self.send_header(k, v)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(data)
        except Exception as e:  # 后端没起或超时
            msg = ("backend unreachable: %s" % e).encode()
            self.send_response(502)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(msg)))
            self.end_headers()
            if self.command != "HEAD":
                self.wfile.write(msg)

    def _serve_static(self):
        path = self.translate_path(self.path)
        clean = self.path.split("?")[0]
        if not os.path.exists(path) and "." not in os.path.basename(clean):
            self.path = "/index.html"  # SPA 路由兜底
        if self.command == "HEAD":
            return super().do_HEAD()
        return super().do_GET()

    def _dispatch(self):
        if self._is_api():
            return self._proxy()
        return self._serve_static()

    do_GET = _dispatch
    do_HEAD = _dispatch
    do_POST = _dispatch
    do_PUT = _dispatch
    do_PATCH = _dispatch
    do_DELETE = _dispatch
    do_OPTIONS = _dispatch


if __name__ == "__main__":
    if not os.path.isdir(ROOT):
        sys.exit("找不到 %s，请先解压 web 产物" % ROOT)
    ThreadingHTTPServer.daemon_threads = True
    httpd = ThreadingHTTPServer(("0.0.0.0", PORT), Handler)
    print("静态: %s" % ROOT)
    print("反代: %s → %s" % (BACKEND, ":" + str(PORT)))
    print("打开: http://127.0.0.1:%d" % PORT)
    httpd.serve_forever()
