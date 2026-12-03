#!/bin/bash
# 启动公网隧道（localhost.run 免费版，域名每次重连会变，最新地址见 localhost-run.log）
# 注意：免费版会限速、会断线，地址每次重连都会变，不要把它当成永久地址发给别人。
# 想长期稳定对外提供，请用自己的服务器 + 域名，或 Cloudflare Tunnel 等隧道服务。
# 如果你的网络需要代理才能连 SSH，在 ssh 命令里加上 -o ProxyCommand="..." 即可。
DIR="$(dirname "$0")"
setsid nohup ssh -o StrictHostKeyChecking=accept-new -o ServerAliveInterval=30 -R 80:localhost:8768 nokey@localhost.run > "$DIR/localhost-run.log" 2>&1 < /dev/null &
echo "隧道启动中，地址见 $DIR/localhost-run.log"
