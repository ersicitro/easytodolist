#!/bin/bash
# 自测：跑逻辑用例，并把四个界面离屏渲染成 PNG（不需要录屏权限）
set -euo pipefail

cd "$(dirname "$0")"

TMP=".build-check"
OUT="${1:-$TMP}"
LIB=(Sources/AppDelegate.swift Sources/Diag.swift Sources/HotKeyCenter.swift Sources/LoginItem.swift
     Sources/PanelPresenter.swift Sources/PanelView.swift Sources/Store.swift Sources/Theme.swift)

mkdir -p "$TMP" "$OUT"

echo "▸ 编译并运行逻辑自测"
swiftc -target "$(uname -m)-apple-macos13.0" -module-name TodoBarTests \
  -o "$TMP/tests" "${LIB[@]}" Tests/main.swift
"$TMP/tests"

echo ""
echo "▸ 渲染界面视觉稿到 $OUT"
swiftc -target "$(uname -m)-apple-macos13.0" -module-name TodoBarPreview \
  -o "$TMP/render" "${LIB[@]}" Preview/main.swift
"$TMP/render" "$OUT"
