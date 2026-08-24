#!/bin/bash
# 构建「待办」菜单栏应用：编译 Swift 源码并打包成 .app
set -euo pipefail

cd "$(dirname "$0")"

APP_NAME="待办"
BUNDLE_ID="com.todobar.app"
EXECUTABLE="TodoBar"
VERSION="1.0"
DEPLOY_TARGET="13.0"

DIST="dist"
APP_DIR="$DIST/$APP_NAME.app"
MACOS_DIR="$APP_DIR/Contents/MacOS"
RES_DIR="$APP_DIR/Contents/Resources"

ARCH="$(uname -m)"

echo "▸ 清理"
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"

echo "▸ 编译（$ARCH, macOS $DEPLOY_TARGET+）"
swiftc \
  -O -whole-module-optimization \
  -target "$ARCH-apple-macos$DEPLOY_TARGET" \
  -module-name TodoBar \
  -o "$MACOS_DIR/$EXECUTABLE" \
  Sources/*.swift

echo "▸ 写入 Info.plist"
cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleName</key><string>$APP_NAME</string>
	<key>CFBundleDisplayName</key><string>$APP_NAME</string>
	<key>CFBundleExecutable</key><string>$EXECUTABLE</string>
	<key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>$VERSION</string>
	<key>CFBundleVersion</key><string>$VERSION</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>LSMinimumSystemVersion</key><string>$DEPLOY_TARGET</string>
	<key>LSUIElement</key><true/>
	<key>NSPrincipalClass</key><string>NSApplication</string>
	<key>NSSupportsAutomaticTermination</key><false/>
	<key>NSSupportsSuddenTermination</key><false/>
	<key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

printf 'APPL????' > "$APP_DIR/Contents/PkgInfo"

if [ -f "Resources/AppIcon.icns" ]; then
  cp "Resources/AppIcon.icns" "$RES_DIR/AppIcon.icns"
fi

echo "▸ 签名（ad-hoc）"
codesign --force --sign - --timestamp=none "$APP_DIR" >/dev/null 2>&1 || \
  echo "  ⚠︎ 签名失败，可忽略（仅影响系统设置中登录项的显示方式）"

echo "✓ 已生成 $APP_DIR"
