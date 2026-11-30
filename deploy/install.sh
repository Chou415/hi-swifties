#!/usr/bin/env bash
# Hi, Swifties 后端一键部署（Ubuntu / Debian，需 root 或 sudo）
# 用法：sudo bash install.sh [端口]
set -euo pipefail

PORT="${1:-8787}"
APP=/opt/hi-swifties
SRC="$(cd "$(dirname "$0")/.." && pwd)"

echo "==> 检查 Node.js"
if ! command -v node >/dev/null 2>&1; then
  echo "    未安装，开始安装 Node 20"
  if command -v apt-get >/dev/null 2>&1; then
    curl -fsSL https://deb.nodesource.com/setup_20.x | bash -
    apt-get install -y nodejs
  else
    echo "请先安装 Node 18+ 再执行本脚本"; exit 1
  fi
fi
node -v

echo "==> 创建目录 $APP"
mkdir -p "$APP"
rsync -a --delete --exclude 'data' "$SRC/server" "$APP/" 2>/dev/null || {
  rm -rf "$APP/server"; cp -r "$SRC/server" "$APP/server"
}
mkdir -p "$APP/server/data/uploads"

echo "==> 写入 systemd 服务"
sed "s/Environment=PORT=.*/Environment=PORT=$PORT/" "$SRC/deploy/hi-swifties.service" > /etc/systemd/system/hi-swifties.service
systemctl daemon-reload
systemctl enable hi-swifties >/dev/null 2>&1 || true
systemctl restart hi-swifties
sleep 1

echo "==> 健康检查"
if curl -fsS "http://127.0.0.1:$PORT/health" >/dev/null; then
  echo "    后端已在 $PORT 端口运行"
else
  echo "    启动失败，查看日志：journalctl -u hi-swifties -n 50 --no-pager"
  exit 1
fi

echo "==> 检查 nginx"
if ! command -v nginx >/dev/null 2>&1; then
  echo "    未安装 nginx，如需 80 端口反代请执行：apt-get install -y nginx"
  echo "    然后：cp $SRC/deploy/nginx.conf /etc/nginx/conf.d/hi-swifties.conf && nginx -s reload"
fi

IP=$(curl -fsS -m 5 https://api.ipify.org 2>/dev/null || echo "<服务器公网IP>")
echo ""
echo "完成。App 构建时使用："
echo "  flutter build apk --release --dart-define=API_BASE_URL=http://$IP:$PORT"
echo "  自检：curl http://$IP:$PORT/health"
