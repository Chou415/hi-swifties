#!/usr/bin/env bash
# 一条命令出包并发布：arm64 单架构（约 26MB，通用包 47MB 的一半）
# 用法：tool/release_apk.sh [--no-publish]
# 依赖：本机 Flutter/JDK/Android SDK、到服务器的 ssh 私钥、服务器上能 curl 本机 8080。

set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(grep -E '^version:' pubspec.yaml | head -1 | sed 's/version:[[:space:]]*//' | tr -d '\r')
NAME=${VERSION%%+*}
BUILD=${VERSION##*+}
APK="build/app/outputs/flutter-apk/app-arm64-v8a-release.apk"
SERVER=ubuntu@43.134.216.151
SSH_KEY=/home/user/.config/hiswift_ed25519
REMOTE_DIR=/opt/hi-swifties/public/dl
REMOTE_NAME="HiSwifties-${NAME}-arm64.apk"
SURVEY_KEY=swifties-survey-2026

echo "==> 版本 ${NAME} / build ${BUILD}"

# CI 里生成的版本常量在本地不会自动更新，出包前先同步，避免「我的」页显示旧版本号
cat > lib/app_version.dart <<EOF
/// 由 release_apk.sh 依据 pubspec.yaml 生成，别手改。
const String kAppVersion = '${NAME}';
const int kAppBuild = ${BUILD};
EOF

echo "==> flutter build apk（split-per-abi，只发 arm64）"
# 注意：--target-platform 只裁 Flutter 引擎，插件 AAR（barhopper / image_processing）
# 仍会把三套 .so 打进来，体积几乎不变。必须用 --split-per-abi 才能真按 ABI 裁掉。
flutter build apk --release \
  --split-per-abi \
  --dart-define=API_BASE_URL=https://api.hiswifties.cn

[ -f "$APK" ] || { echo "没有产物：$APK" >&2; exit 1; }
SIZE=$(stat -f%z "$APK" 2>/dev/null || stat -c%s "$APK")
MD5=$(md5sum "$APK" 2>/dev/null || md5 -q "$APK")
SHA=$(sha256sum "$APK" 2>/dev/null | cut -d' ' -f1 || shasum -a 256 "$APK" | cut -d' ' -f1)
echo "==> ${APK} ${SIZE}B md5=${MD5}"

if [ "${1:-}" = "--no-publish" ]; then
  echo "已跳过发布"; exit 0
fi

echo "==> 上传到服务器（断点续传）"
rsync --partial --inplace -e "ssh -i ${SSH_KEY} -o StrictHostKeyChecking=no -o IdentitiesOnly=yes" \
  "$APK" "${SERVER}:/home/ubuntu/${REMOTE_NAME}"

ssh -i "$SSH_KEY" -o IdentitiesOnly=yes "$SERVER" bash -s -- "$REMOTE_NAME" "$REMOTE_DIR" <<'EOS'
set -e
NAME="$1"; DIR="$2"
sudo -n mv "/home/ubuntu/$NAME" "$DIR/$NAME"
sudo -n chmod 644 "$DIR/$NAME"
ls -lh "$DIR/$NAME"
EOS

echo "==> 调用发布接口"
ssh -i "$SSH_KEY" -o IdentitiesOnly=yes "$SERVER" bash -s -- \
  "$NAME" "$BUILD" "$SIZE" "$SHA" "$REMOTE_NAME" "$SURVEY_KEY" <<'EOS'
set -e
V="$1"; B="$2"; S="$3"; H="$4"; F="$5"; K="$6"
curl -s -X POST http://127.0.0.1:8080/api/app/release \
  -H "Content-Type: application/json" -H "x-survey-key: $K" \
  -d "{\"version\":\"$V\",\"build\":$B,\"url\":\"https://hiswifties.cn/dl/$F\",\"size\":$S,\"sha256\":\"$H\",\"force\":false,\"notes\":[\"图片加载提速：大图按屏幕取档、上传即生成缩略图\",\"安装包改为 arm64 单架构，体积约减半\"]}"
echo
echo "==> 线上版本："
curl -s https://hiswifties.cn/api/app/version
echo
EOS
