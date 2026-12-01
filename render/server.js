// Render 常驻 Node 服务入口。
// 把 Node 原生请求适配成 Web Request，交给与 Netlify 同一份路由逻辑处理。

import http from "node:http";
import { createHandler } from "./core.js";
import * as store from "./github-store.js";

const handler = createHandler(store);
const PORT = Number(process.env.PORT || 10000);

const server = http.createServer(async (req, res) => {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const body = Buffer.concat(chunks);

  const request = new Request(`http://${req.headers.host || "localhost"}${req.url}`, {
    method: req.method || "GET",
    headers: req.headers,
    body: ["GET", "HEAD"].includes(req.method || "GET") ? undefined : body,
  });

  try {
    const response = await handler.handle(request);
    res.statusCode = response.status;
    response.headers.forEach((value, key) => res.setHeader(key, value));
    const out = Buffer.from(await response.arrayBuffer());
    res.end(out);
  } catch (e) {
    console.error("[server] 未处理异常：", e);
    res.writeHead(500, { "Content-Type": "application/json; charset=utf-8" });
    res.end(JSON.stringify({ message: "服务异常，请稍后再试" }));
  }
});

server.listen(PORT, () => {
  console.log(`Hi, Swifties Render API → http://127.0.0.1:${PORT}`);
});
