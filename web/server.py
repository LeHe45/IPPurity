#!/usr/bin/env python3
"""IP 纯度网页版 v2.0：静态页面 + 接口代理。

为什么需要代理：
- ip-api.com 免费版只支持 HTTP，浏览器从 HTTPS 页面直接调会被混用内容拦截，
  所以代理 / 机房 / 移动检测走本服务的 /api/ipapi 代理。
- EDNS 解析器出口（edns.ip-api.com）、Cloudflare trace、RDAP 也走服务端代理，
  浏览器只直连支持 CORS 的 HTTPS 接口（ipwho.is、ipinfo.io、cloudflare-dns.com）。
"""
import json
import re
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

ROOT = __file__.rsplit("/", 1)[0]
FIELDS = "status,message,country,countryCode,regionName,city,zip,lat,lon,timezone,isp,org,as,mobile,proxy,hosting,query"
IPV4 = re.compile(r"^\d{1,3}(\.\d{1,3}){3}$")
IPV6 = re.compile(r"^[0-9a-fA-F:.%]+$")
TIMEOUT = 12


def valid_ip(s):
    if not s:
        return False
    if ":" in s:
        return bool(IPV6.match(s)) and s.count(":") >= 2
    if not IPV4.match(s):
        return False
    return all(0 <= int(p) <= 255 for p in s.split("."))


class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _send_json(self, code, obj):
        body = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _proxy_json(self, url, ua="IPPurity/2.0"):
        """GET 一个 JSON 接口，成功原样透传；失败返回规范 fail JSON。"""
        req = urllib.request.Request(url, headers={"User-Agent": ua})
        try:
            with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
                data = r.read()
            # 校验确实是 JSON，坏数据不透传
            json.loads(data)
            self.send_response(200)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
        except urllib.error.HTTPError as e:
            self._send_json(502, {"status": "fail", "message": "upstream HTTP %d" % e.code})
        except Exception as e:
            self._send_json(502, {"status": "fail", "message": str(e)})

    def do_GET(self):
        parsed = urlparse(self.path)
        if parsed.path == "/api/ipapi":
            qs = parse_qs(parsed.query)
            ip = (qs.get("ip") or [""])[0].strip()
            if not valid_ip(ip):
                return self._send_json(400, {"status": "fail", "message": "invalid query"})
            try:
                req = urllib.request.Request(
                    "http://ip-api.com/json/%s?fields=%s" % (ip, FIELDS),
                    headers={"User-Agent": "IPPurity/1.0"},
                )
                with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
                    data = r.read()
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
            except Exception as e:
                self._send_json(502, {"status": "fail", "message": str(e)})
            return
        if parsed.path == "/api/edns":
            # EDNS 解析器出口：ip-api.com 的公开端点，返回 {dns: {geo, ip}}
            return self._proxy_json("https://edns.ip-api.com/json")
        if parsed.path == "/api/cf-trace":
            # Cloudflare trace：官方 cdn-cgi/trace，原文是 key=value 文本行；
            # 转成 JSON 返回，失败返回规范 fail JSON
            try:
                req = urllib.request.Request(
                    "https://www.cloudflare.com/cdn-cgi/trace",
                    headers={"User-Agent": "IPPurity/2.0"},
                )
                with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
                    text = r.read().decode("utf-8", "replace")
                fields = {}
                for line in text.splitlines():
                    if "=" in line:
                        k, v = line.split("=", 1)
                        fields[k.strip()] = v.strip()
                if "ip" not in fields or "colo" not in fields:
                    return self._send_json(502, {"status": "fail", "message": "bad trace response"})
                fields["status"] = "ok"
                return self._send_json(200, fields)
            except urllib.error.HTTPError as e:
                return self._send_json(502, {"status": "fail", "message": "upstream HTTP %d" % e.code})
            except Exception as e:
                return self._send_json(502, {"status": "fail", "message": str(e)})
        if parsed.path == "/api/rdap":
            qs = parse_qs(parsed.query)
            ip = (qs.get("ip") or [""])[0].strip()
            if not valid_ip(ip):
                return self._send_json(400, {"status": "fail", "message": "invalid query"})
            # RDAP：rdap.org 引导重定向，公开免 Key
            return self._proxy_json(
                "https://rdap.org/ip/%s" % ip,
                ua="IPPurity/2.0",
            )
        if parsed.path in ("/", "/index.html"):
            try:
                with open("%s/index.html" % ROOT, "rb") as f:
                    data = f.read()
            except FileNotFoundError:
                return self._send_json(404, {"error": "not found"})
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)
            return
        return self._send_json(404, {"error": "not found"})


if __name__ == "__main__":
    ThreadingHTTPServer(("0.0.0.0", 8768), Handler).serve_forever()
