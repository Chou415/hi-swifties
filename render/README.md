# Hi, Swifties · Render 后端

从 Netlify Functions 迁出的常驻 Node 服务，路由逻辑与 `netlify/functions/_lib/handler.js` 保持一致。

## 目录

- `core.js`：路由与业务逻辑，导出 `createHandler(storage)`；存储由注入适配器提供。
- `github-store.js`：私有 GitHub 仓库持久化适配器（db.json + blobs/ 子目录）。
- `server.js`：Node http 入口，把原生请求适配成 Web Request，并托管 `public/` 下的 Web 版页面。
- `public/`：Flutter Web（PWA）编译产物，由 `.github/workflows/web-pwa.yml` 每次构建后自动同步；接口与页面同源，浏览器打开根路径即为 App。
- `package.json`：零依赖，`npm start` 启动。

## 静态托管

- 根路径 `/` 返回 `public/index.html`；`/api`、`/auth`、`/admin`、`/uploads/`、`/v/`、`/health` 仍走接口。
- 找不到带扩展名的文件返回 404，无扩展名路径回落 `index.html`（前端路由）。
- 文本类资源（js/json/wasm 等）按 `Accept-Encoding: gzip` 压缩，压缩结果在进程内缓存。

## Render 配置

- Runtime: Node
- Root Directory: `render`
- Build Command: `npm install`（无第三方依赖，可留空）
- Start Command: `npm start`
- 端口：Render 注入 `PORT`，代码已读取 `process.env.PORT`。

## 环境变量

| 变量 | 说明 | 默认值 |
| --- | --- | --- |
| `GH_DATA_TOKEN` | 私有数据仓库的细粒度 PAT， Contents 读写权限 | 无（必填） |
| `GH_DATA_REPO` | 数据仓库 `owner/repo` | `Chou415/hi-swifties-data` |
| `GH_DATA_BRANCH` | 数据分支 | `main` |
| `GH_DATA_FILE` | 数据库文件名 | `db.json` |
| `GH_MEDIA_TOKEN` | 大视频 Release 上传通道令牌 | 无 |
| `GH_MEDIA_REPO` | 视频仓库 | `Chou415/hi-swifties-media` |
| `GH_MEDIA_TAG` | Release tag | `videos` |
| `SURVEY_KEY` | 问卷/站长接口校验码 | `swifties-survey-2026` |
| `INVITE_FREE` | 跳过邀请码（仅调试用） | 关 |

## 数据仓库准备

1. 新建私有仓库 `hi-swifties-data`，默认分支 `main`。
2. 生成细粒度 PAT：仅授权该仓库的 Contents 读写。
3. 首次启动若 `db.json` 不存在，服务按空库初始化；邀请码种子可通过 `/admin/import` 灌入。
