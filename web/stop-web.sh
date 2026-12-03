#!/bin/bash
# 停止 IP 纯度网页版 + 公网隧道
pkill -f "python3 server.py" 2>/dev/null
pkill -f "localhost:8768" 2>/dev/null
echo "已停止"
