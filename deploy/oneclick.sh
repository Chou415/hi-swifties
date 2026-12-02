#!/usr/bin/env bash
# Hi, Swifties 后端一键部署（Ubuntu 22.04 / 24.04 / 26.04，2核2G 起）
# 用法：sudo bash oneclick.sh
# 做的事：装 Node 20+（官方二进制，不依赖 apt 源）→ 拉 self-host 后端 → systemd 常驻 → 监听 80 端口

set -euo pipefail

APP_DIR=/opt/hi-swifties
DATA_DIR=$APP_DIR/data
REPO_TGZ="https://codeload.github.com/Chou415/hi-swifties/tar.gz/refs/heads/master"
NODE_VER=v22.11.0

[ "$(id -u)" = "0" ] || { echo "请用 root 运行：sudo bash oneclick.sh"; exit 1; }

echo "== 1/6 基础环境"
export DEBIAN_FRONTEND=noninteractive
apt-get update -y -qq
apt-get install -y -qq curl xz-utils ca-certificates tar >/dev/null

echo "== 2/6 Node 20+"
NEED_NODE=1
if command -v node >/dev/null 2>&1; then
  MAJ=$(node -v | sed 's/v//' | cut -d. -f1)
  [ "$MAJ" -ge 20 ] && NEED_NODE=0
fi
if [ "$NEED_NODE" = "1" ]; then
  ARCH=$(uname -m)
  if [ "$ARCH" = "aarch64" ]; then NA=arm64; else NA=x64; fi
  cd /tmp
  OK=0
  for BASE in https://nodejs.org/dist https://npmmirror.com/mirrors/node; do
    echo "   尝试下载 Node：$BASE"
    if curl -fsSL --max-time 180 -o node.tar.xz "$BASE/$NODE_VER/node-$NODE_VER-linux-$NA.tar.xz"; then
      tar -xJf node.tar.xz -C /usr/local --strip-components=1
      OK=1
      break
    fi
  done
  [ "$OK" = "1" ] || { echo "Node 下载失败，请检查网络后重试"; exit 1; }
fi
node -v

echo "== 3/6 拉取后端代码"
mkdir -p "$APP_DIR" "$DATA_DIR"
cd /tmp
curl -fsSL --max-time 180 -o repo.tar.gz "$REPO_TGZ"
rm -rf /tmp/hs-pkg && mkdir -p /tmp/hs-pkg
tar -xzf repo.tar.gz -C /tmp/hs-pkg --strip-components=1
cp -f /tmp/hs-pkg/self-host/server.js \
      /tmp/hs-pkg/self-host/core.js \
      /tmp/hs-pkg/self-host/github-store.js \
      /tmp/hs-pkg/self-host/local-store.js \
      /tmp/hs-pkg/self-host/package.json "$APP_DIR"/
mkdir -p "$APP_DIR/tools"
cp -f /tmp/hs-pkg/self-host/tools/*.mjs "$APP_DIR/tools/" 2>/dev/null || true

echo "== 4/6 注册 systemd 服务"
cat > /etc/systemd/system/hi-swifties.service <<'EOF'
[Unit]
Description=Hi, Swifties API
After=network-online.target
Wants=network-online.target

[Service]
WorkingDirectory=/opt/hi-swifties
Environment=STORAGE=local
Environment=DATA_DIR=/opt/hi-swifties/data
Environment=PORT=80
Environment=INVITE_FREE=1
Environment=SURVEY_KEY=swifties-survey-2026
ExecStart=/usr/local/bin/node server.js
Restart=always
RestartSec=3
User=root

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable hi-swifties >/dev/null 2>&1 || true
systemctl restart hi-swifties

echo "== 5/6 健康检查"
sleep 3
if curl -sf --max-time 10 http://127.0.0.1/health; then
  echo
else
  echo "启动异常，最近日志："
  journalctl -u hi-swifties -n 30 --no-pager || true
  exit 1
fi

echo "== 6/6 完成"
IP=$(curl -s --max-time 8 https://api.ipify.org || echo "服务器IP")
echo "接口地址：http://$IP"
echo "数据目录：$DATA_DIR"
echo "查看日志：journalctl -u hi-swifties -f"
