// Cloudflare Worker 入口：与 Node/Render 版共用同一份 core.js 路由与 GitHub 存储适配器。
// Worker 环境变量通过 fetch(request, env) 注入，挂到 globalThis.__env 供 core/store 读取。

import { createHandler } from "../render/core.js";
import * as store from "../render/github-store.js";

const handler = createHandler(store);

export default {
  async fetch(request, env) {
    globalThis.__env = env;
    return handler.handle(request);
  },
};
