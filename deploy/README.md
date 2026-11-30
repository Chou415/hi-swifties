# 后端部署说明

零依赖 Node 服务（Node 18+），数据落在 `server/data/db.json`，上传文件在 `server/data/uploads/`。

## 一键部署（Ubuntu / Debian）

```bash
scp -r server deploy root@<服务器IP>:/tmp/hi-swifties/
ssh root@<服务器IP> "bash /tmp/hi-swifties/deploy/install.sh 8787"
```

脚本会：装 Node 20（缺则装）→ 复制到 `/opt/hi-swifties` → 注册 systemd 开机自启 → 健康检查。

## 放行端口

云厂商安全组放行 8787（或装 nginx 走 80）。

```bash
ufw allow 8787/tcp    # 或 ufw allow 80/tcp
```

## 验证

```bash
curl http://<服务器IP>:8787/health
```

返回 `{"ok":true,...}` 即可。

## 打包 App

```bash
flutter build apk --release --dart-define=API_BASE_URL=http://<服务器IP>:8787
```

App 启动会先探 2.5 秒 `/health`，可达则全程走云端，不可达自动转本地。

## 备份

`server/data/` 整个目录拷走即完成备份（账号、帖子、视频元数据、上传文件都在里面）。
