#!/usr/bin/env python3
"""IP 纯度网页版：静态页面 + ip-api.com 代理。

为什么需要代理：ip-api.com 免费版只支持 HTTP，iPhone 浏览器从 HTTPS 页面
直接调会被混用内容拦截；所以浏览器只直连 ipwho.is（HTTPS），ip-api.com
的代理 / 机房 / 移动检测走本服务的 /api/ipapi 代理。
"""
import json
import re
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

ROOT = __file__.rsplit("/", 1)[0]
FIELDS = "status,message,country,countryCode,regionName,city,zip,lat,lon,timezone,isp,org,as,mobile,proxy,hosting,query"
IPV4 = re.compile(r"^\d{1,3}(\.\d{1,3}){3}$")
IPV6 = re.compile(r"^[0-9a-fA-F:.%]+$")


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
                with urllib.request.urlopen(req, timeout=12) as r:
                    data = r.read()
                self.send_response(200)
                self.send_header("Content-Type", "application/json; charset=utf-8")
                self.send_header("Content-Length", str(len(data)))
                self.end_headers()
                self.wfile.write(data)
            except Exception as e:
                self._send_json(502, {"status": "fail", "message": str(e)})
            return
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
