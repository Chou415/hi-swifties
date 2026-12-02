# Hi, Swifties 后端 · 自托管包

这是 App 的后端（接口 + 图片/视频存储），**零 npm 依赖**，只要一台能公网访问的机器和 Node 20。
不需要 GitHub、不需要 Antideploy，数据全部存在你自己机器的磁盘上。

> 你现在的线上后端跑在 `hi-swifties-api.antideploy.app`（Antideploy 免费实例），国内移动网络打不开它。
> 这个包就是给"换到自己机器"准备的。

---

## 一、最快跑起来（有 Docker 的机器）

```bash
# 1. 解压后进目录
cd hi-swifties-selfhost

# 2. 生成配置，把 SURVEY_KEY 改成你自己的
cp .env.example .env
vi .env

# 3. 起服务
docker compose up -d --build

# 4. 自检
curl http://127.0.0.1:8080/health
```

看到 JSON（`{"ok":true,...}`）就成了。数据落在 `./data`，备份就备份这一个目录。

## 二、没有 Docker（直接装 Node）

```bash
# Node 20+
node -v

cd hi-swifties-selfhost
STORAGE=local DATA_DIR=./data SURVEY_KEY=换成你的串 PORT=8080 node server.js
```

放后台常驻（systemd）：

```ini
# /etc/systemd/system/hi-swifties.service
[Unit]
Description=Hi Swifties API
After=network.target

[Service]
WorkingDirectory=/opt/hi-swifties-selfhost
Environment=STORAGE=local
Environment=DATA_DIR=/opt/hi-swifties-selfhost/data
Environment=SURVEY_KEY=换成你的串
Environment=PORT=8080
ExecStart=/usr/bin/node server.js
Restart=always
User=www-data

[Install]
WantedBy=multi-user.target
```

```bash
sudo systemctl enable --now hi-swifties
```

## 三、把现有的帖子和图片搬过来（重要）

新机器上跑一次迁移脚本，把线上私有仓里的 `db.json` 和全部图片/视频拉下来：

```bash
GH_DATA_TOKEN=你的GitHub令牌 node tools/migrate-from-github.mjs
```

- 令牌去 GitHub → Settings → Developer settings → **Fine-grained tokens** 建，
  只给 `Chou415/hi-swifties-data` 这一个仓库的 **Contents: Read** 权限即可。
- 默认拉到 `./data`，拉完 `db.json`、`blobs/` 都在里面，直接启动就能看到旧数据。
- 不搬也可以，新部署是一个空站（用户要重新注册）。

## 四、套 HTTPS（App 要求 https）

Node 本身只说 http，前面必须有一层反代。用 Caddy 最省事：

```
# /etc/caddy/Caddyfile
api.你的域名.com {
    reverse_proxy 127.0.0.1:8080
}
```

```bash
sudo systemctl reload caddy
```

Caddy 会自动申请证书。Nginx 也行，记得给上传留够体积：

```nginx
client_max_body_size 32m;
proxy_read_timeout 120s;
```

## 五、让 App 指到新地址

在手机上打开 App → 登录页底部「服务器地址」→ 填 `https://api.你的域名.com` → 保存。
之后「重连」应显示已连接云端，发帖、头像都会落到新服务器。

如果想让 App 出厂就默认指向新域名，告诉我域名，我改 `API_BASE_URL` 重新打包 APK。

## 六、几条要注意的

- **必须持久磁盘**：用免费的无盘托管（如某些 Serverless）会丢图，这个包是给有磁盘的机器用的。
- **备份**：`data/` 目录 = 全部身家，定期打包。
- **别用小内存机器跑视频**：上传是分片的，1GB 内存也能跑，但磁盘要留够。
- **防火墙**：8080 可以对内网开放，公网只开 443。
