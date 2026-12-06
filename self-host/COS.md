# 切到腾讯云 COS（什么时候切、怎么切）

## 现在是什么状态

生产用 `STORAGE=local`，一切存在 `/opt/hi-swifties/data`（`db.json` + `blobs/`）。
`cos-store.js` 已经写好并接进 `server.js`，但没有配密钥，所以睡着不干活。

## 什么时候切

满足任意两条就值得切：

- 视频总量 > 15 GB（现在 84 MB）
- 晚间同时在线 > 30 人，或开始有人反馈「看视频卡/转圈」
- 服务器带宽跑满（腾讯云默认 5 Mbps，约 0.6 MB/s）
- `free -m` 的 available 长期 < 300 MB

## 切换步骤

1. 腾讯云控制台建一个存储桶（私有读写），记下 `Bucket` 和 `Region`（如 `ap-shanghai`）。
2. 建一个子账号，只授权这个桶的 `GetObject/PutObject/DeleteObject`，拿到 SecretId / SecretKey。
3. 在 systemd 里加环境变量（`systemctl edit hi-swifties` 或直接改 unit）：

```
Environment=STORAGE=cos
Environment=COS_BUCKET=swifties-1250000000
Environment=COS_REGION=ap-shanghai
Environment=COS_SECRET_ID=...
Environment=COS_SECRET_KEY=...
Environment=COS_PREFIX=hi-swifties/
```

4. 先把现有数据搬上去（key 原样保留，存的是同一个 base64 文本，所以能对上）：

```
cd /opt/hi-swifties
node tools/migrate-to-cos.mjs
```

5. `systemctl restart hi-swifties`，看日志里是不是 `[storage] mode=cos`，然后打开首页、翻一条带视频的帖子确认能播。
6. 确认没问题后再删本地 `data/blobs`（先留几天备份更稳）。

## 回滚

把 `STORAGE=cos` 改回 `STORAGE=local` 重启即可，本地数据没删就还能用（切换期间新写入的数据不会自动回流，需要从 COS 反向拉一遍）。

## 以后要做的优化（现在没做）

- 视频/图片在 COS 里改成直接存二进制，省掉 base64 那 33% 的体积和解码开销。
- 播放链接改走 CDN 域名，服务器只发 JSON，彻底不吃带宽。
- 上传改成客户端直传（`presignPut` 已经写好放着），服务器不再中转大文件。
