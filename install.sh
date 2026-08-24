#!/bin/bash
# 构建并安装到 ~/Applications，然后启动
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="待办"
DEST_DIR="$HOME/Applications"
DEST="$DEST_DIR/$APP_NAME.app"

./build.sh

echo "▸ 安装到 $DEST"
mkdir -p "$DEST_DIR"
# 先退出正在运行的实例，避免覆盖时二进制被占用
pkill -x TodoBar >/dev/null 2>&1 || true
sleep 0.4
ditto "dist/$APP_NAME.app" "$DEST.tmp"
if [ -d "$DEST" ]; then
  rm -rf "$DEST.old" && mv "$DEST" "$DEST.old"
fi
mv "$DEST.tmp" "$DEST"
rm -rf "$DEST.old"

echo "▸ 启动"
open "$DEST"

echo "✓ 完成：菜单栏右侧会出现 ✓ 图标，点击即可展开面板"
