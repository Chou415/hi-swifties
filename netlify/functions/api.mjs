// Netlify Function v2 入口：一个函数接住全部后端路由
import { handle } from "./_lib/handler.js";

export default async function (req) {
  return handle(req);
}

export const config = {
  path: ["/api/*", "/auth/*", "/uploads/*", "/health", "/admin/*"],
};
