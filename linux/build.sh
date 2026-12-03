#!/usr/bin/env bash
# IP 纯度检测 · Linux 版构建脚本
# 用 PyInstaller 把 ip-purity.py 打成单文件可执行程序 dist/ippurity。
# 在 GitHub Actions 的 ubuntu runner 上跑：./build.sh
set -euo pipefail
cd "$(dirname "$0")"

pip install -r requirements.txt
pyinstaller --onefile --name ippurity ip-purity.py

echo "构建完成：dist/ippurity"
ls -lh dist/ippurity
