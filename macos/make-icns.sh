#!/bin/bash
# make-icns.sh — 把 iOS 工程里现有的 1024 图标转成 macOS 的 .icns
#
# 用法（在 macos/ 目录下执行）：
#   ./make-icns.sh
#
# 产物：./IPPurity.icns（与本脚本同目录）
#   构建时 Xcode 会把它（Resources 阶段）打进 App bundle：
#   IPPurity-macOS.app/Contents/Resources/IPPurity.icns
#   Info.plist 里的 CFBundleIconFile = "IPPurity"（不带扩展名）指向它。
#
# 注意：sips 和 iconutil 只有 macOS 自带，Linux 上跑不了。
# 本机是 Linux 时脚本会直接报错退出；在 Mac 或 GitHub 的 macos runner 上跑。
#
# 图标来源（不复制、不改动）：
#   ../IPPurity/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png（1024x1024）
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$SCRIPT_DIR/../IPPurity/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
OUT="$SCRIPT_DIR/IPPurity.icns"

if [ "$(uname -s)" != "Darwin" ]; then
    echo "错误：make-icns.sh 只能在 macOS 上跑（需要 sips / iconutil），当前系统是 $(uname -s)。" >&2
    echo "在 Mac 或 GitHub macos runner 上执行 ./make-icns.sh。" >&2
    exit 1
fi

command -v sips >/dev/null 2>&1 || { echo "错误：找不到 sips。" >&2; exit 1; }
command -v iconutil >/dev/null 2>&1 || { echo "错误：找不到 iconutil。" >&2; exit 1; }

[ -f "$SRC" ] || { echo "错误：找不到图标源文件：$SRC" >&2; exit 1; }

ICONSET="$(mktemp -d)/IPPurity.iconset"
mkdir -p "$ICONSET"
trap 'rm -rf "$(dirname "$ICONSET")"' EXIT

# macOS 图标各尺寸（@2x 是同尺寸的 2 倍像素）
sips -z 16 16     "$SRC" --out "$ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32     "$SRC" --out "$ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32     "$SRC" --out "$ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64     "$SRC" --out "$ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128   "$SRC" --out "$ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256   "$SRC" --out "$ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256   "$SRC" --out "$ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512   "$SRC" --out "$ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512   "$SRC" --out "$ICONSET/icon_512x512.png" >/dev/null
sips -z 1024 1024 "$SRC" --out "$ICONSET/icon_512x512@2x.png" >/dev/null

iconutil -c icns "$ICONSET" -o "$OUT"
echo "已生成：$OUT"
