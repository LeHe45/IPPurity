#!/bin/bash
# 启动 IP 纯度网页版（端口 8768）
cd "$(dirname "$0")"
setsid nohup python3 server.py > web-server.log 2>&1 < /dev/null &
echo "IP 纯度网页版已启动，本地地址 http://localhost:8768/"
