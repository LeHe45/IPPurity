#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""IP 纯度检测 · Linux 命令行版 v2.0.0

只用 Python 标准库，不依赖 requests 等第三方包。

三接口并行查询（与 iOS v2.0 同一套逻辑）：
  - ipwho.is（HTTPS）：地理、运营商、ASN
  - ip-api.com（只支持 HTTP，免费版 HTTPS 会失败）：proxy / hosting / mobile
    免费版限流 45 次/分钟；失败重试一次（间隔 1 秒）
  - ipinfo.io（HTTPS，免 Key）：第三源，用于多源比对

主显示：三个概率（纯度 / 机房 / 代理）+ 一句话结论 + 适用场景四项，
规则与 iOS 版 IPModels.swift 完全一致：
  机房概率：接口报机房 95；没报但运营商/ASN 像云厂商 80；否则 5
  代理概率：接口报代理 95，否则 5
  纯度概率：代理+机房 3；代理 5；机房 10；疑似机房段 45；移动 75；干净住宅 95
  等级只按纯度划分：纯净 >=85、良好 60-84、一般 30-59、较差 8-29、污染 <8
  统一结论 isDatacenter：接口报机房，或运营商/ASN 含云厂商关键词。
旧版 100 分起扣评分保留为一行 legacy 参考（代理 -50、机房 -40、移动 -10）。

新增检测段（与 iOS v2.0 对应，全部标准库实测）：
  --connectivity  连通性：44 站分组 HEAD 探测（每站 3 轮取中位数）+ 全球延迟 13 站
                  （每站 3 轮 GET Range 取最快，超时 6 秒，见 build-129 口径）
  --ai-risk       AI 风险：Claude 2 端点 + GPT 4 端点 GET 实测 + 本机评估分
  --deep          深度查询：多源比对、18 端口、DNSBL 4 zone、DNS 泄露、STUN、
                  Cloudflare trace、RDAP、人机流量启发式
  --full          以上全部
  --watch         持续监测：目标 IP 每 60 秒静默刷新 + 连通性每轮重测（与 iOS
                  进界面自动实时测对应；自动检测失败不退出、只写一行提示）
做不出的项显示“暂不支持”，不编数据。

终端 UI（与 iOS build-129 首页对应）：🌍 位置行 + 三概率进度条 + 可达 X/44
hero 摘要行 + 风险两格（AI 风险页）；三列详情在终端排不下，用列表代替，
不编三列假数据；主题只有终端配色（跟随终端），不另设深色/浅色开关。

用法：
    python3 ip-purity.py              查本机 IP（基础检测）
    python3 ip-purity.py 8.8.8.8      查指定 IP
    python3 ip-purity.py 8.8.8.8 --full          基础 + 连通 + AI 风险 + 深度
    python3 ip-purity.py --connectivity          只加连通性
    python3 ip-purity.py --ai-risk                只加 AI 风险
    python3 ip-purity.py --deep                   只加深度查询
    python3 ip-purity.py --history    看历史（最多 20 条）
    python3 ip-purity.py --clear-history   清空历史
    python3 ip-purity.py 8.8.8.8 --copy    查完把 IP 复制到剪贴板（尽力而为）
    python3 ip-purity.py --watch           持续监测本机 IP（60 秒一轮，Ctrl+C 停）
    python3 ip-purity.py 8.8.8.8 --watch --watch-interval 30
                                            持续监测指定 IP，30 秒一轮
"""

import argparse
import ipaddress
import json
import os
import random
import shutil
import socket
import struct
import subprocess
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime
from pathlib import Path

VERSION = "2.0.0"
TIMEOUT = 15  # 秒，主接口超时（与 iOS URLSession 15 秒一致）
HISTORY_PATH = Path.home() / ".config" / "ippurity" / "history.json"
HISTORY_MAX = 20

API_FIELDS = (
    "status,message,query,country,regionName,city,zip,lat,lon,"
    "timezone,isp,org,as,proxy,hosting,mobile"
)
USER_AGENT = "IPPurity-Linux/2.0"
BROWSER_UA = (
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 "
    "(KHTML, like Gecko) Chrome/126.0 Safari/537.36"
)

# 机房关键词表 —— 与 IPModels.swift looksLikeDatacenter 照抄
DATACENTER_KEYWORDS = [
    "amazon", "google", "microsoft", "azure", "alibaba", "aliyun",
    "tencent", "cloud", "digitalocean", "linode", "vultr", "ovh",
    "hetzner", "choopa", "datacenter", "data center", "hosting",
    "server", "oracle", "akamai", "cloudflare", "leaseweb",
    "upcloud", "kamatera", "contabo", "dedicated", "colocation",
]

# 等级：按纯度概率划分（与 IPModels.swift PurityLevel.level(forPurity:) 一致）
# (下限, 名称, ANSI 颜色, 建议)
LEVELS = [
    (85, "纯净", "\033[32m", "非常干净的住宅 IP，大多数平台都会放行。"),
    (60, "良好", "\033[36m", "整体干净，个别风控严格的平台可能多一道验证。"),
    (30, "一般", "\033[33m", "有一定机房或代理特征，部分平台可能限流或弹验证。"),
    (8, "较差", "\033[38;5;208m", "机房 / 代理特征明显，很多平台会拦截或要求验证。"),
    (0, "污染", "\033[31m", "高风险 IP，建议换回干净的住宅网络后再试。"),
]
RESET = "\033[0m"
BOLD = "\033[1m"
DIM = "\033[2m"
GREEN = "\033[32m"
YELLOW = "\033[33m"
RED = "\033[31m"


def use_color() -> bool:
    """输出到终端时才上色，重定向到文件/管道时不输出 ANSI 码。"""
    return sys.stdout.isatty()


COLOR = use_color()


def paint(text: str, code: str) -> str:
    return f"{code}{text}{RESET}" if COLOR else text


# ---------------------------------------------------------------- 概率 / 结论
def looks_like_datacenter(org: str, isp: str, asn: str) -> bool:
    text = f"{org} {isp} {asn}".lower()
    return any(k in text for k in DATACENTER_KEYWORDS)


def probabilities(is_proxy: bool, is_hosting: bool, is_mobile: bool,
                  org: str, isp: str, asn: str):
    """返回 (纯度, 机房, 代理)，与 IPModels.swift 完全一致。"""
    datacenter = is_hosting or looks_like_datacenter(org, isp, asn)
    hosting_prob = 95 if is_hosting else (
        80 if looks_like_datacenter(org, isp, asn) else 5)
    proxy_prob = 95 if is_proxy else 5
    if is_proxy:
        purity = 3 if is_hosting else 5
    elif is_hosting:
        purity = 10
    elif looks_like_datacenter(org, isp, asn):
        purity = 45
    elif is_mobile:
        purity = 75
    else:
        purity = 95
    return purity, hosting_prob, proxy_prob, datacenter


def level_for_purity(purity: int):
    for minimum, name, color, advice in LEVELS:
        if purity >= minimum:
            return name, color, advice
    return "污染", "\033[31m", LEVELS[-1][3]


def verdict_text(is_proxy: bool, is_datacenter: bool, is_mobile: bool) -> str:
    if is_proxy:
        return "检测到代理出口，多数平台会重点审查。"
    if is_datacenter:
        return "机房 IP，适合跑服务，不适合需要真人环境的场景。"
    if is_mobile:
        return "移动网络 IP，纯度中等，日常使用没问题。"
    return "干净的住宅 IP，适用面广。"


def ip_type_text(is_proxy: bool, is_hosting: bool, is_mobile: bool,
                 is_datacenter: bool) -> str:
    if is_datacenter:
        return "机房 / 数据中心"
    if is_mobile:
        return "移动网络"
    if is_proxy:
        return "代理出口"
    return "家庭宽带 / 住宅"


def scenarios(is_proxy: bool, is_datacenter: bool, is_mobile: bool,
              hosting_prob: int):
    """适用场景四项：(名称, 状态, 原因)，规则与 IPModels.swift scenarios 一致。"""
    out = []
    # AI 工具：代理→不建议；机房概率 >=80→慎用；否则可用
    if is_proxy:
        out.append(("AI 工具", "不建议", "代理出口常被 AI 服务拦截"))
    elif hosting_prob >= 80:
        out.append(("AI 工具", "慎用", "机房 IP 可能触发 AI 服务的人机验证"))
    else:
        out.append(("AI 工具", "可用", "干净 IP，AI 服务通常直接放行"))
    # 电商平台：代理→不建议；机房→不建议；移动→慎用；否则可用
    if is_proxy:
        out.append(("电商平台", "不建议", "代理 IP 容易触发电商风控"))
    elif is_datacenter:
        out.append(("电商平台", "不建议", "电商风控严格，机房 IP 容易封号"))
    elif is_mobile:
        out.append(("电商平台", "慎用", "移动 IP 偶发验证"))
    else:
        out.append(("电商平台", "可用", "干净 IP，风控通过率高"))
    # 视频流媒体：代理/机房→慎用；否则可用
    if is_proxy:
        out.append(("视频流媒体", "慎用", "代理可能影响地区解锁"))
    elif is_datacenter:
        out.append(("视频流媒体", "慎用", "机房 IP 部分流媒体会限速或屏蔽"))
    else:
        out.append(("视频流媒体", "可用", "网络干净，播放稳定"))
    # 游戏娱乐：代理或机房→慎用；否则可用
    if is_proxy or is_datacenter:
        out.append(("游戏娱乐", "慎用", "机房或代理可能影响延迟与账号安全"))
    else:
        out.append(("游戏娱乐", "可用", "延迟与风控影响小"))
    return out


def scenario_color(status: str) -> str:
    return {"可用": GREEN, "慎用": YELLOW, "不建议": RED}.get(status, "")


# ---------------------------------------------------------------- 旧版评分（legacy 参考行，逻辑保留）
def legacy_score_and_deductions(is_proxy: bool, is_hosting: bool, is_mobile: bool):
    score = 100
    deductions = []
    if is_proxy:
        score -= 50
        deductions.append(("检测到代理 / VPN / Tor 出口", 50))
    if is_hosting:
        score -= 40
        deductions.append(("机房 / 数据中心 IP", 40))
    if is_mobile:
        score -= 10
        deductions.append(("移动蜂窝网络", 10))
    return max(0, score), deductions


def legacy_level_for(score: int):
    for minimum, name, color, advice in [
        (90, "纯净", "\033[32m", ""), (70, "良好", "\033[36m", ""),
        (50, "一般", "\033[33m", ""), (30, "较差", "\033[38;5;208m", ""),
        (0, "污染", "\033[31m", ""),
    ]:
        if score >= minimum:
            return name
    return "污染"


# ---------------------------------------------------------------- 通用网络
def fetch_json(url: str, label: str, timeout: float = TIMEOUT):
    """返回 (数据 dict 或 None, 错误信息或 None)。失败只记错，不抛异常。"""
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8", "replace")), None
    except urllib.error.HTTPError as e:
        return None, f"{label} 返回 HTTP {e.code}"
    except urllib.error.URLError as e:
        return None, f"{label} 连接失败：{e.reason}"
    except (TimeoutError, OSError) as e:
        return None, f"{label} 超时或网络错误：{e}"
    except (ValueError, UnicodeDecodeError) as e:
        return None, f"{label} 返回了无法解析的数据：{e}"


def fetch_text(url: str, timeout: float = TIMEOUT):
    """返回 (文本或 None, 延迟毫秒或 None, 错误或 None)。"""
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    start = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            text = resp.read().decode("utf-8", "replace")
            return text, int((time.monotonic() - start) * 1000), None
    except urllib.error.HTTPError as e:
        return None, None, f"HTTP {e.code}"
    except Exception as e:  # noqa: BLE001 - 探测失败只记录
        return None, None, str(e)


def status_for_code(code: int) -> str:
    """与 NetworkProbes.swift statusFor 一致：ok / restricted / failed。"""
    if 200 <= code <= 399 or code == 401:
        return "ok"
    if 403 <= code <= 599:
        return "restricted"
    return "failed"


CHALLENGE_WORDS = [
    "Attention Required", "Just a moment", "cf-challenge",
    "Verify you are human", "are you a robot",
]


def http_head_probe(url: str, timeout: float = 6):
    """HEAD 探测：返回 (状态 ok/restricted/timeout/failed, 状态码, 延迟毫秒)。"""
    req = urllib.request.Request(url, method="HEAD", headers={
        "User-Agent": BROWSER_UA, "Accept": "*/*"})
    start = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return "ok", resp.status, int((time.monotonic() - start) * 1000)
    except urllib.error.HTTPError as e:
        return status_for_code(e.code), e.code, int((time.monotonic() - start) * 1000)
    except (TimeoutError, socket.timeout):
        return "timeout", None, None
    except Exception:  # noqa: BLE001
        return "failed", None, None


def http_get_range_probe(url: str, timeout: float = 6):
    """GET Range 探测（只取首字节，轻量；206/200 都算通）：返回 (状态, 状态码, 延迟毫秒)。
    与 iOS build-129 的 httpRangeProbe 一致：不走 HEAD（个别站会把 HEAD 挂起拖慢），
    量的是整次 HTTP 请求耗时（含 DNS 与建连），不是纯 TCP 建连。"""
    req = urllib.request.Request(url, method="GET", headers={
        "User-Agent": BROWSER_UA, "Accept": "*/*", "Range": "bytes=0-0"})
    start = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            resp.read(1)
            return "ok", resp.status, int((time.monotonic() - start) * 1000)
    except urllib.error.HTTPError as e:
        return status_for_code(e.code), e.code, int((time.monotonic() - start) * 1000)
    except (TimeoutError, socket.timeout):
        return "timeout", None, None
    except Exception:  # noqa: BLE001
        return "failed", None, None


def http_get_probe(url: str, timeout: float = 10):
    """GET 探测（只读前 8KB，判断拦截页）：返回 (状态, 状态码, 延迟毫秒, 是否被拦截)。"""
    req = urllib.request.Request(url, method="GET", headers={
        "User-Agent": BROWSER_UA,
        "Accept": "text/html,application/xhtml+xml,*/*",
        "Accept-Language": "en-US,en;q=0.9"})
    start = time.monotonic()
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            head = resp.read(8192).decode("utf-8", "replace")
            ms = int((time.monotonic() - start) * 1000)
            challenged = resp.status == 403 or any(w in head for w in CHALLENGE_WORDS)
            return status_for_code(resp.status), resp.status, ms, challenged
    except urllib.error.HTTPError as e:
        ms = int((time.monotonic() - start) * 1000)
        try:
            head = e.read(8192).decode("utf-8", "replace")
        except Exception:  # noqa: BLE001
            head = ""
        challenged = e.code == 403 or any(w in head for w in CHALLENGE_WORDS)
        return status_for_code(e.code), e.code, ms, challenged
    except (TimeoutError, socket.timeout):
        return "timeout", None, None, False
    except Exception:  # noqa: BLE001
        return "failed", None, None, False


def tcp_probe(host: str, port: int, timeout: float = 5):
    """TCP 端口探测：返回 (是否通, 延迟毫秒)。"""
    start = time.monotonic()
    try:
        with socket.create_connection((host, port), timeout=timeout):
            return True, int((time.monotonic() - start) * 1000)
    except Exception:  # noqa: BLE001
        return False, None


# ---------------------------------------------------------------- 主查询（三源）
def fetch_report(ip: str | None):
    """三源并行查，返回 (报告 dict, 错误信息列表, 三源原始数据)。"""
    who_url = f"https://ipwho.is/{ip}" if ip else "https://ipwho.is/"
    api_url = (
        f"http://ip-api.com/json/{ip}?fields={API_FIELDS}"
        if ip
        else f"http://ip-api.com/json/?fields={API_FIELDS}"
    )
    info_url = f"https://ipinfo.io/{ip}/json" if ip else "https://ipinfo.io/json"

    def fetch_api_with_retry():
        data, err = fetch_json(api_url, "ip-api.com")
        if data is None:
            # ip-api.com 偶发超时/失败时重试一次（与 iOS 一致，间隔 1 秒）
            time.sleep(1)
            data, err = fetch_json(api_url, "ip-api.com")
        return data, err

    with ThreadPoolExecutor(max_workers=3) as pool:
        who_f = pool.submit(fetch_json, who_url, "ipwho.is")
        api_f = pool.submit(fetch_api_with_retry)
        info_f = pool.submit(fetch_json, info_url, "ipinfo.io")
        who, who_err = who_f.result()
        api, api_err = api_f.result()
        info, info_err = info_f.result()

    errors = [e for e in (who_err, api_err, info_err) if e]
    if who is None and api is None:
        raise RuntimeError("主要接口都失败了：\n  " + "\n  ".join(errors))
    if api is not None and api.get("status") == "fail":
        raise RuntimeError(f"ip-api.com 查询失败：{api.get('message') or '未知原因'}")
    if who is not None and who.get("success") is False:
        raise RuntimeError("ipwho.is 查询失败：该 IP 无数据")

    who_conn = (who or {}).get("connection") or {}
    asn = who_conn.get("asn")
    asn_text = f"AS{asn}" if asn is not None else (api or {}).get("as") or "-"
    who_tz = (who or {}).get("timezone") or {}

    info_loc = ((info or {}).get("loc") or "").split(",")
    info_lat = info_lon = None
    try:
        if len(info_loc) == 2:
            info_lat, info_lon = float(info_loc[0]), float(info_loc[1])
    except ValueError:
        pass

    # 三源原始数据（多源比对用）
    breakdown = {
        "who": {
            "country": (who or {}).get("country") or "-",
            "region": (who or {}).get("region") or "-",
            "city": (who or {}).get("city") or "-",
            "asn": asn_text,
            "isp": who_conn.get("isp") or who_conn.get("org") or "-",
            "lat": (who or {}).get("latitude"),
            "lon": (who or {}).get("longitude"),
        },
        "api": {
            "country": (api or {}).get("country") or "-",
            "region": (api or {}).get("regionName") or "-",
            "city": (api or {}).get("city") or "-",
            "asn": (api or {}).get("as") or "-",
            "isp": (api or {}).get("isp") or "-",
            "lat": (api or {}).get("lat"),
            "lon": (api or {}).get("lon"),
        },
        "info": {
            "country": (info or {}).get("country") or "-",
            "region": (info or {}).get("region") or "-",
            "city": (info or {}).get("city") or "-",
            "asn": (info or {}).get("org") or "-",
            "isp": (info or {}).get("org") or "-",
            "lat": info_lat,
            "lon": info_lon,
        },
    }

    is_proxy = bool((api or {}).get("proxy"))
    is_hosting = bool((api or {}).get("hosting"))
    is_mobile = bool((api or {}).get("mobile"))
    isp = who_conn.get("isp") or (api or {}).get("isp") or (info or {}).get("org") or "-"
    org = who_conn.get("org") or (api or {}).get("org") or (info or {}).get("org") or "-"
    purity, hosting_prob, proxy_prob, is_datacenter = probabilities(
        is_proxy, is_hosting, is_mobile, org, isp, asn_text)
    level_name, level_color, advice = level_for_purity(purity)
    legacy_score, deductions = legacy_score_and_deductions(
        is_proxy, is_hosting, is_mobile)

    lat = (who or {}).get("latitude")
    if lat is None:
        lat = (api or {}).get("lat")
    if lat is None:
        lat = info_lat
    lon = (who or {}).get("longitude")
    if lon is None:
        lon = (api or {}).get("lon")
    if lon is None:
        lon = info_lon

    report = {
        "ip": (who or {}).get("ip") or (api or {}).get("query")
              or (info or {}).get("ip") or ip or "未知",
        "country": (who or {}).get("country") or (api or {}).get("country")
                   or (info or {}).get("country") or "-",
        "country_code": (who or {}).get("country_code")
                        or (api or {}).get("countryCode")
                        or (info or {}).get("country") or "",
        "region": (who or {}).get("region") or (api or {}).get("regionName")
                  or (info or {}).get("region") or "-",
        "city": (who or {}).get("city") or (api or {}).get("city")
                or (info or {}).get("city") or "-",
        "zip": (who or {}).get("postal") or (api or {}).get("zip")
               or (info or {}).get("postal") or "-",
        "latitude": lat,
        "longitude": lon,
        "timezone": who_tz.get("id") or (api or {}).get("timezone")
                    or (info or {}).get("timezone") or "-",
        "isp": isp,
        "org": org,
        "asn": asn_text,
        "is_proxy": is_proxy,
        "is_hosting": is_hosting,
        "is_mobile": is_mobile,
        "is_datacenter": is_datacenter,
        "purity": purity,
        "hosting_prob": hosting_prob,
        "proxy_prob": proxy_prob,
        "level": level_name,
        "score": legacy_score,  # legacy 旧评分，历史兼容用
        "checked_at": datetime.now().isoformat(timespec="seconds"),
    }
    report["_deductions"] = deductions
    report["_advice"] = advice
    report["_level_color"] = level_color
    report["_breakdown"] = breakdown
    return report, errors, breakdown


# ---------------------------------------------------------------- 连通性
# 选站表与 DeepModels.swift PlatformCatalog 完全一致（44 站）
PLATFORMS = [
    # 中国 12
    ("baidu.com", "百度", "https://www.baidu.com/", "中国"),
    ("bilibili.com", "哔哩哔哩", "https://www.bilibili.com/", "中国"),
    ("douyin.com", "抖音", "https://www.douyin.com/", "中国"),
    ("jd.com", "京东", "https://www.jd.com/", "中国"),
    ("taobao.com", "淘宝", "https://www.taobao.com/", "中国"),
    ("qq.com", "腾讯 QQ", "https://www.qq.com/", "中国"),
    ("wechat.com", "微信", "https://wechat.com/", "中国"),
    ("zhihu.com", "知乎", "https://www.zhihu.com/", "中国"),
    ("weibo.com", "微博", "https://weibo.com/", "中国"),
    ("mi.com", "小米", "https://www.mi.com/", "中国"),
    ("deepseek.com", "DeepSeek", "https://www.deepseek.com/", "中国"),
    ("xiaohongshu.com", "小红书", "https://www.xiaohongshu.com/", "中国"),
    # 日本 8
    ("yahoo.co.jp", "Yahoo! JP", "https://www.yahoo.co.jp/", "日本"),
    ("line.me", "LINE", "https://line.me/", "日本"),
    ("rakuten.co.jp", "乐天", "https://www.rakuten.co.jp/", "日本"),
    ("nintendo.co.jp", "任天堂", "https://www.nintendo.co.jp/", "日本"),
    ("softbank.jp", "软银", "https://www.softbank.jp/", "日本"),
    ("pixiv.net", "Pixiv", "https://www.pixiv.net/", "日本"),
    ("amazon.co.jp", "亚马逊日本", "https://www.amazon.co.jp/", "日本"),
    ("google.co.jp", "谷歌日本", "https://www.google.co.jp/", "日本"),
    # 美国 16
    ("apple.com", "Apple", "https://www.apple.com/", "美国"),
    ("google.com", "Google", "https://www.google.com/", "美国"),
    ("youtube.com", "YouTube", "https://www.youtube.com/", "美国"),
    ("github.com", "GitHub", "https://github.com/", "美国"),
    ("chatgpt.com", "ChatGPT", "https://chatgpt.com/", "美国"),
    ("claude.ai", "Claude", "https://claude.ai/", "美国"),
    ("grok.com", "Grok", "https://grok.com/", "美国"),
    ("instagram.com", "Instagram", "https://www.instagram.com/", "美国"),
    ("facebook.com", "Facebook", "https://www.facebook.com/", "美国"),
    ("whatsapp.com", "WhatsApp", "https://www.whatsapp.com/", "美国"),
    ("discord.com", "Discord", "https://discord.com/", "美国"),
    ("x.com", "X", "https://x.com/", "美国"),
    ("reddit.com", "Reddit", "https://www.reddit.com/", "美国"),
    ("amazon.com", "Amazon", "https://www.amazon.com/", "美国"),
    ("netflix.com", "Netflix", "https://www.netflix.com/", "美国"),
    ("microsoft.com", "Microsoft", "https://www.microsoft.com/", "美国"),
    # 全球 8
    ("cloudflare.com", "Cloudflare", "https://www.cloudflare.com/", "全球"),
    ("wikipedia.org", "Wikipedia", "https://www.wikipedia.org/", "全球"),
    ("open.spotify.com", "Spotify", "https://open.spotify.com/", "全球"),
    ("telegram.org", "Telegram", "https://telegram.org/", "全球"),
    ("tiktok.com", "TikTok", "https://www.tiktok.com/", "全球"),
    ("npmjs.com", "npm", "https://www.npmjs.com/", "全球"),
    ("cdn.jsdelivr.net", "jsDelivr", "https://cdn.jsdelivr.net/", "全球"),
    ("deepl.com", "DeepL", "https://www.deepl.com/", "全球"),
]

# 全球延迟 13 站，与 DeepModels.swift latencyTargets 一致
LATENCY_TARGETS = [
    ("百度", "中国", "https://www.baidu.com/"),
    ("谷歌日本", "日本", "https://www.google.co.jp/"),
    ("亚马逊日本", "日本", "https://www.amazon.co.jp/"),
    ("谷歌新加坡", "新加坡", "https://www.google.com.sg/"),
    ("Cloudflare", "全球", "https://www.cloudflare.com/"),
    ("GitHub", "美国", "https://github.com/"),
    ("谷歌美国", "美国", "https://www.google.com/"),
    ("亚马逊美国", "美国", "https://www.amazon.com/"),
    ("微软", "美国", "https://www.microsoft.com/"),
    ("苹果", "美国", "https://www.apple.com/"),
    ("亚马逊德国", "德国", "https://www.amazon.de/"),
    ("谷歌英国", "英国", "https://www.google.co.uk/"),
    ("亚马逊澳洲", "澳大利亚", "https://www.amazon.com.au/"),
]

REGION_ORDER = ["中国", "日本", "美国", "全球"]
ROUNDS_PER_PLATFORM = 3


def median_ms(rounds):
    """多轮中位数（只算已测出且未超时的轮次），与 PlatformProbe.medianMs 一致。"""
    done = sorted(ms for ms in rounds if ms is not None and ms >= 0)
    if not done:
        return None
    return done[len(done) // 2]


def probe_platform(platform):
    """一个平台跑 3 轮 HEAD（每轮间隔 0.12 秒，与 iOS 一致），返回结果 dict。"""
    _id, name, url, region = platform
    rounds = []
    saw_response = False
    saw_restricted = False
    for r in range(ROUNDS_PER_PLATFORM):
        status, _code, ms = http_head_probe(url, timeout=6)
        if status in ("ok", "restricted"):
            saw_response = True
            if status == "restricted":
                saw_restricted = True
            rounds.append(ms if ms is not None else -1)
        else:
            rounds.append(-1)
        if r < ROUNDS_PER_PLATFORM - 1:
            time.sleep(0.12)
    if not saw_response:
        final = "timeout"
    elif saw_restricted:
        final = "restricted"
    else:
        final = "ok"
    return {"id": _id, "name": name, "url": url, "region": region,
            "rounds": rounds, "median": median_ms(rounds), "status": final}


def probe_latency_target(target):
    """全球延迟一个站点：3 轮 GET Range 顺序跑、取最快（与 iOS build-129 一致），
    每轮超时 6 秒；返回 (name, region, 状态, 最快延迟毫秒)。
    注意：3 轮是顺序跑、不是并行——13 站已经并行了，再并行 3 轮会把并发
    冲到 39 路，出口代理一挤反而把每轮都拖慢，取最快也就失真了。"""
    name, region, url = target
    best = None
    saw_timeout = saw_failed = False
    for r in range(3):
        status, _code, ms = http_get_range_probe(url, 6)
        if status in ("ok", "restricted"):
            if ms is not None:
                best = ms if best is None else min(best, ms)
        elif status == "timeout":
            saw_timeout = True
        else:
            saw_failed = True
        if r < 2:
            time.sleep(0.1)
    if best is not None:
        return {"name": name, "region": region, "status": "ok", "ms": best}
    return {"name": name, "region": region,
            "status": "failed" if saw_failed else "timeout", "ms": None}


def run_connectivity():
    """44 站分批并发（每批 8 个，与 iOS batchSize 一致）+ 全球延迟 13 站。"""
    results = []
    for start in range(0, len(PLATFORMS), 8):
        batch = PLATFORMS[start:start + 8]
        with ThreadPoolExecutor(max_workers=8) as pool:
            results.extend(list(pool.map(probe_platform, batch)))
    # 全球延迟：13 站并行，每站 3 轮 GET Range 取最快（build-129 口径）
    with ThreadPoolExecutor(max_workers=13) as pool:
        latency = list(pool.map(probe_latency_target, LATENCY_TARGETS))
    # 按原表顺序排回
    order = {name: i for i, (name, _r, _u) in enumerate(LATENCY_TARGETS)}
    latency.sort(key=lambda x: order[x["name"]])
    return results, latency


def latency_grade(ms):
    if ms is None:
        return "-"
    if ms <= 150:
        return "快"
    if ms <= 350:
        return "一般"
    return "慢"


# ---------------------------------------------------------------- AI 风险
AI_ENDPOINTS = {
    "Claude": [
        ("Claude", "https://claude.ai/"),
        ("Anthropic", "https://www.anthropic.com/"),
    ],
    "GPT": [
        ("ChatGPT", "https://chatgpt.com/"),
        ("OpenAI API", "https://api.openai.com/v1/models"),
        ("Codex", "https://chatgpt.com/codex"),
        ("GitHub Copilot", "https://github.com/"),
    ],
}


def assess_ai_service(name, endpoints, purity):
    """测一个服务：端点逐个 GET 实测；评分规则与 AIRiskService.swift 一致。"""
    results = []
    for ep_name, url in endpoints:
        status, code, ms, challenged = http_get_probe(url, timeout=10)
        results.append({"name": ep_name, "url": url, "status": status,
                        "code": code, "ms": ms, "challenged": challenged})
    any_responded = any(r["status"] in ("ok", "restricted") for r in results)
    any_challenged = any(r["challenged"] for r in results)
    if not any_responded:
        return {"service": name, "endpoints": results, "score": None,
                "level": "无法评估",
                "advice": "服务端点不可达，无法评估，请检查网络后重试。"}
    if any_challenged:
        score = min(purity, 25)
        return {"service": name, "endpoints": results, "score": score,
                "level": "高风险",
                "advice": "服务端点返回了人机验证拦截，当前 IP 访问该服务受限。"}
    score = purity
    if score >= 70:
        level, advice = "低风险", "IP 干净，服务端点通畅，正常使用。"
    elif score >= 50:
        level, advice = "中风险", "有一定风险特征，个别操作可能触发验证。"
    else:
        level, advice = "高风险", "风险特征明显，服务可能拦截或要求验证，建议换干净 IP。"
    return {"service": name, "endpoints": results, "score": score,
            "level": level, "advice": advice}


def run_ai_risk(purity):
    out = {}
    with ThreadPoolExecutor(max_workers=2) as pool:
        futs = {pool.submit(assess_ai_service, name, eps, purity): name
                for name, eps in AI_ENDPOINTS.items()}
        for fut in as_completed(futs):
            out[futs[fut]] = fut.result()
    return [out["Claude"], out["GPT"]]


# ---------------------------------------------------------------- 深度查询
PORTS = [
    ("8.8.8.8", 53, "DNS"), ("8.8.8.8", 443, "HTTPS"), ("8.8.8.8", 80, "HTTP"),
    ("1.1.1.1", 443, "HTTPS"), ("1.1.1.1", 53, "DNS"),
    ("8.8.8.8", 22, "SSH"), ("8.8.8.8", 25, "SMTP"), ("8.8.8.8", 587, "SMTP 提交"),
    ("8.8.8.8", 465, "SMTPS"), ("8.8.8.8", 993, "IMAPS"), ("8.8.8.8", 995, "POP3S"),
    ("8.8.8.8", 143, "IMAP"), ("8.8.8.8", 110, "POP3"), ("8.8.8.8", 21, "FTP"),
    ("8.8.8.8", 3306, "MySQL"), ("8.8.8.8", 3389, "RDP"),
    ("8.8.8.8", 8080, "HTTP 备用"), ("8.8.8.8", 8443, "HTTPS 备用"),
]

DNSBL_ZONES = [
    ("zen.spamhaus.org", "Spamhaus ZEN"),
    ("bl.spamcop.net", "SpamCop"),
    ("cbl.abuseat.org", "Abuseat CBL"),
    ("dnsbl.dronebl.org", "DroneBL"),
]

STUN_SERVERS = ["stun.l.google.com", "stun.cloudflare.com"]

# Cloudflare 节点代码→城市对照表（与 NetworkProbes.swift coloCities 一致）
COLO_CITIES = {
    "HKG": "香港", "NRT": "东京", "SIN": "新加坡", "LAX": "洛杉矶", "SJC": "圣何塞",
    "IAD": "华盛顿", "FRA": "法兰克福", "LHR": "伦敦", "SYD": "悉尼", "ICN": "首尔",
    "TPE": "台北", "BKK": "曼谷", "BOM": "孟买", "AMS": "阿姆斯特丹", "CDG": "巴黎",
    "MAD": "马德里", "GRU": "圣保罗", "JNB": "约翰内斯堡", "DXB": "迪拜", "DOH": "多哈",
    "KIX": "大阪", "SEA": "西雅图", "ORD": "芝加哥", "DFW": "达拉斯", "MIA": "迈阿密",
    "YYZ": "多伦多", "MEL": "墨尔本", "AKL": "奥克兰", "DEL": "德里", "CGK": "雅加达",
    "MNL": "马尼拉", "HAN": "河内", "KUL": "吉隆坡", "ZRH": "苏黎世", "VIE": "维也纳",
    "CPH": "哥本哈根", "ARN": "斯德哥尔摩", "OSL": "奥斯陆", "HEL": "赫尔辛基", "DUB": "都柏林",
    "EWR": "纽约", "BOS": "波士顿", "ATL": "亚特兰大", "DEN": "丹佛", "PHX": "菲尼克斯",
}


def build_comparison(breakdown):
    """多源比对 6 行：国家/地区/城市/ASN/运营商/经纬度，三源并排。"""
    def coord(src):
        lat, lon = src.get("lat"), src.get("lon")
        if lat is None or lon is None:
            return "-"
        return f"{lat:.2f}, {lon:.2f}"

    rows = []
    for field, key in [("国家", "country"), ("地区", "region"), ("城市", "city"),
                       ("ASN", "asn"), ("运营商", "isp")]:
        rows.append((field, breakdown["who"][key], breakdown["api"][key],
                     breakdown["info"][key]))
    rows.append(("经纬度", coord(breakdown["who"]), coord(breakdown["api"]),
                 coord(breakdown["info"])))
    return rows


def traffic_kind(report):
    """人机流量启发式（DeepQueryService.buildTraffic）：机房/代理→机器，
    移动→混合，其余→人类。界面写明是启发式，仅供参考。"""
    if report["is_proxy"] or report["is_hosting"]:
        return "机器流量特征"
    if report["is_mobile"]:
        return "混合流量特征"
    return "人类流量特征"


def dnsbl_check(ip, zone, timeout=6):
    """DNSBL 反查：只支持 IPv4；命中（解析到 127.0.0.x）返回 listed，
    未收录 clean，查不到 failed。按 NetworkProbes.swift 注释，命中返回
    127.0.0.x——解析到别的地址（如沙箱 DNS 的通配解析）不算命中。"""
    if len(ip.split(".")) != 4:
        return "failed"
    host = ".".join(reversed(ip.split("."))) + "." + zone
    try:
        with ThreadPoolExecutor(max_workers=1) as pool:
            fut = pool.submit(socket.getaddrinfo, host, None)
            infos = fut.result(timeout=timeout)
        addrs = {info[4][0] for info in infos}
        if any(a.startswith("127.") for a in addrs):
            return "listed"
        return "failed"
    except socket.gaierror:
        return "clean"
    except Exception:  # noqa: BLE001 - 超时或其他错误都算查不到
        return "failed"


def system_resolve(host, timeout=6):
    try:
        with ThreadPoolExecutor(max_workers=1) as pool:
            fut = pool.submit(socket.getaddrinfo, host, 80,
                              socket.AF_INET, socket.SOCK_STREAM)
            infos = fut.result(timeout=timeout)
        return sorted({info[4][0] for info in infos})
    except Exception:  # noqa: BLE001
        return []


def doh_resolve(host, timeout=8):
    data, _err = fetch_json(
        f"https://cloudflare-dns.com/dns-query?name={host}&type=A",
        "DoH", timeout=timeout)
    if not data:
        return []
    out = []
    for ans in data.get("Answer") or []:
        v = ans.get("data") or ""
        if len(v.split(".")) == 4:
            out.append(v)
    return out


def fetch_edns_resolver():
    data, _err = fetch_json("https://edns.ip-api.com/json", "EDNS")
    if not data:
        return None
    dns = data.get("dns") or {}
    if not dns.get("ip"):
        return None
    return {"ip": dns["ip"], "geo": dns.get("geo") or "-"}


def stun_probe(host, port=3478, timeout=5):
    """STUN RFC 5389 Binding Request，手写（与 NetworkProbes.swift 一致）。
    返回 (本机出口 IP 或 None, 延迟毫秒)。"""
    txn = bytes(random.randint(0, 255) for _ in range(12))
    req = b"\x00\x01\x00\x00\x21\x12\xa4\x42" + txn
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.settimeout(timeout)
    start = time.monotonic()
    try:
        sock.sendto(req, (host, port))
        data, _addr = sock.recvfrom(2048)
        ms = int((time.monotonic() - start) * 1000)
        return parse_stun_mapped_ip(data), ms
    except Exception:  # noqa: BLE001
        return None, None
    finally:
        sock.close()


def parse_stun_mapped_ip(data):
    """解析 XOR-MAPPED-ADDRESS (0x0020)，拿不到试 MAPPED-ADDRESS (0x0001)。"""
    if len(data) < 20 or data[0] != 0x01 or data[1] != 0x01:
        return None
    cookie = b"\x21\x12\xa4\x42"
    offset = 20
    while offset + 4 <= len(data):
        atype = (data[offset] << 8) | data[offset + 1]
        length = (data[offset + 2] << 8) | data[offset + 3]
        vstart = offset + 4
        if vstart + length > len(data):
            return None
        if atype == 0x0020 and length >= 8 and data[vstart + 1] == 0x01:
            raw = data[vstart + 4:vstart + 8]
            return ".".join(str(b ^ cookie[i]) for i, b in enumerate(raw))
        if atype == 0x0001 and length >= 8 and data[vstart + 1] == 0x01:
            return ".".join(str(b) for b in data[vstart + 4:vstart + 8])
        offset = vstart + ((length + 3) // 4 * 4)
    return None


def fetch_cloudflare_trace():
    text, ms, _err = fetch_text("https://www.cloudflare.com/cdn-cgi/trace",
                                timeout=10)
    if not text:
        return None
    d = {}
    for line in text.splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            d[k.strip()] = v.strip()
    if "ip" not in d or "colo" not in d:
        return None
    colo = d["colo"]
    return {"ip": d["ip"], "colo": colo,
            "colo_city": COLO_CITIES.get(colo, colo),
            "loc": d.get("loc", "-"), "warp": d.get("warp", "off"),
            "http": d.get("http", "-"), "tls": d.get("tls", "-"), "ms": ms}


def fetch_rdap(ip):
    req = urllib.request.Request(
        f"https://rdap.org/ip/{ip}",
        headers={"User-Agent": USER_AGENT, "Accept": "application/rdap+json"})
    try:
        with urllib.request.urlopen(req, timeout=12) as resp:
            js = json.loads(resp.read().decode("utf-8", "replace"))
    except Exception:  # noqa: BLE001
        return None
    cidr = "-"
    for entry in js.get("cidr0_cidrs") or []:
        prefix = entry.get("v4prefix") or entry.get("v6prefix")
        length = entry.get("length")
        if prefix and length is not None:
            cidr = f"{prefix}/{length}"
            break
    org, abuse = "-", None

    def scan(entities):
        nonlocal org, abuse
        for ent in entities or []:
            roles = ent.get("roles") or []
            vcard = ent.get("vcardArray") or []
            if len(vcard) >= 2:
                for prop in vcard[1] or []:
                    if len(prop) >= 4:
                        if prop[0] == "fn" and org == "-":
                            org = prop[3]
                        if prop[0] == "email" and "abuse" in roles:
                            abuse = prop[3]
            scan(ent.get("entities"))
    scan(js.get("entities"))
    return {"cidr": cidr, "org": org, "abuse": abuse,
            "country": js.get("country") or "-"}


def local_vpn_active():
    """Linux 对应 iOS 的 utun/ppp 检测：看有没有 tun/tap/ppp/wg 接口。"""
    try:
        names = [n for n, _ in socket.if_nameindex()]
        return any(n.startswith(("tun", "tap", "ppp", "wg")) for n in names)
    except Exception:  # noqa: BLE001
        return False


def local_proxy_configured():
    """Linux 对应 iOS 的系统代理检测：环境变量里配了代理即算已配置。"""
    return any(os.environ.get(k) for k in
               ("http_proxy", "https_proxy", "all_proxy",
                "HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY"))


def run_deep(report, breakdown):
    """深度查询全部并行跑，返回结果 dict。"""
    ip = report["ip"]
    out = {"comparison": build_comparison(breakdown),
           "traffic": traffic_kind(report),
           "vpn": local_vpn_active(), "proxy_on": local_proxy_configured()}
    with ThreadPoolExecutor(max_workers=6) as pool:
        ports_f = pool.submit(
            lambda: [(h, p, label, *tcp_probe(h, p, 5)) for h, p, label in PORTS])
        dnsbl_f = pool.submit(
            lambda: [(label, dnsbl_check(ip, zone)) for zone, label in DNSBL_ZONES]
            if len(ip.split(".")) == 4 else
            [(label, "failed") for _zone, label in DNSBL_ZONES])
        dns_f = pool.submit(_run_dns_leak, report)
        stun_f = pool.submit(_run_stun, ip)
        cf_f = pool.submit(fetch_cloudflare_trace)
        rdap_f = pool.submit(fetch_rdap, ip)
        out["ports"] = ports_f.result()
        out["dnsbl"] = dnsbl_f.result()
        out["dns"] = dns_f.result()
        out["stun"] = stun_f.result()
        out["cloudflare"] = cf_f.result()
        out["rdap"] = rdap_f.result()
    return out


def _run_dns_leak(report):
    edns = fetch_edns_resolver()
    sys_ips = set(system_resolve("example.com"))
    doh_ips = set(doh_resolve("example.com"))
    if sys_ips and doh_ips:
        consistent = bool(sys_ips & doh_ips)
    else:
        consistent = None
    egress_country = report["country"]
    geo = (edns or {}).get("geo") or ""
    if not edns or not egress_country or egress_country == "-":
        verdict = "无法判断"
    elif geo.lower() in egress_country.lower() or \
            egress_country.lower() in geo.lower():
        verdict = "未见泄露"
    else:
        verdict = "可能泄露或分流"
    return {"resolver_ip": (edns or {}).get("ip"),
            "resolver_geo": (edns or {}).get("geo"),
            "sys_ips": sorted(sys_ips), "doh_ips": sorted(doh_ips),
            "consistent": consistent, "verdict": verdict}


def _run_stun(egress_ip):
    results = []
    with ThreadPoolExecutor(max_workers=2) as pool:
        futs = {pool.submit(stun_probe, srv): srv for srv in STUN_SERVERS}
        for fut in as_completed(futs):
            mapped, ms = fut.result()
            results.append({"server": futs[fut], "mapped": mapped, "ms": ms})
    results.sort(key=lambda r: STUN_SERVERS.index(r["server"]))
    mapped = [r["mapped"] for r in results if r["mapped"]]
    if not mapped:
        verdict = "UDP 不通，无法判断"
    elif egress_ip and all(m == egress_ip for m in mapped):
        verdict = "UDP 与 TCP 出口一致"
    elif egress_ip:
        verdict = "UDP 走了不同出口"
    else:
        verdict = "UDP 不通，无法判断"
    return {"results": results, "verdict": verdict}


# ---------------------------------------------------------------- 历史
def load_history():
    try:
        data = json.loads(HISTORY_PATH.read_text(encoding="utf-8"))
        return data if isinstance(data, list) else []
    except (OSError, ValueError):
        return []


def save_history(items):
    HISTORY_PATH.parent.mkdir(parents=True, exist_ok=True)
    HISTORY_PATH.write_text(
        json.dumps(items, ensure_ascii=False, indent=2), encoding="utf-8"
    )


def add_to_history(report):
    items = load_history()
    items = [h for h in items if h.get("ip") != report["ip"]]
    entry = {k: v for k, v in report.items() if not k.startswith("_")}
    items.insert(0, entry)
    save_history(items[:HISTORY_MAX])


def show_history():
    items = load_history()
    if not items:
        print("暂无历史记录。")
        return
    print(f"历史记录（{len(items)} 条，最多 {HISTORY_MAX} 条）")
    print("─" * 56)
    for i, h in enumerate(items, 1):
        purity = h.get("purity")
        if purity is None:  # v1.0 旧历史只有 100 分制 score
            name = legacy_level_for(int(h.get("score", 0)))
            detail = f"{h.get('score', '-'):>3} 分"
        else:
            name = h.get("level", "-")
            detail = f"纯度 {purity:>3}%"
        _n, color, _a = level_for_purity(int(purity) if purity is not None else 0)
        print(f"{i:>2}. {h.get('ip', '-'):>15}  {detail}  {paint(name, color)}  {h.get('checked_at', '')}")


def clear_history():
    if HISTORY_PATH.exists():
        HISTORY_PATH.unlink()
    print("历史记录已清空。")


# ---------------------------------------------------------------- 复制
def copy_to_clipboard(text: str) -> bool:
    """依次试 wl-copy（Wayland）、xclip、xsel；都没有就打印出来提示手动复制。"""
    for cmd, args in (("wl-copy", []), ("xclip", ["-selection", "clipboard"]), ("xsel", ["--clipboard", "--input"])):
        if shutil.which(cmd):
            try:
                subprocess.run([cmd, *args], input=text.encode(), check=True,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                print(f"已复制到剪贴板（{cmd}）：{text}")
                return True
            except (subprocess.SubprocessError, OSError):
                continue
    print(f"未找到 wl-copy / xclip / xsel，无法自动复制，请手动复制：{text}")
    return False


# ---------------------------------------------------------------- 输出
def prob_bar(label: str, pct: int, color: str) -> str:
    """概率进度条（与 iOS/网页版的三概率进度条对应，终端用方块画）：
    纯度 3% 画成 [█░░░░░░░░░░░░░░░░░░░] 3%，不编数、不四舍五入到好看的数。"""
    width = 20
    filled = round(pct * width / 100)
    bar = "█" * filled + "░" * (width - filled)
    return f"  {label} {paint(bar, color)} {paint(f'{pct}%', color + BOLD)}"


def show_report(report, warnings):
    purity = report["purity"]
    name, color, advice = level_for_purity(purity)
    print()
    # Hero 摘要行（与 iOS 首页 hero 对应）：位置 + 三概率 + 等级
    loc = " · ".join(x for x in (report["country"], report["region"], report["city"]) if x and x != "-")
    print(f"  🌍 {loc or '-'}")
    print(prob_bar("纯度", purity, color))
    print(prob_bar("机房", report["hosting_prob"], color))
    print(prob_bar("代理", report["proxy_prob"], color))
    print(f"  {paint(name, color + BOLD)}  "
          f"{paint(f'纯度 {purity}%', color)}  "
          f"{paint(f'机房 {report['hosting_prob']}%', color)}  "
          f"{paint(f'代理 {report['proxy_prob']}%', color)}")
    print(f"  结论：{verdict_text(report['is_proxy'], report['is_datacenter'], report['is_mobile'])}")
    print(f"  {DIM}IP：{report['ip']}{RESET}" if COLOR else f"  IP：{report['ip']}")
    print("─" * 56)
    print("适用场景：")
    for sname, status, reason in scenarios(report["is_proxy"],
                                           report["is_datacenter"],
                                           report["is_mobile"],
                                           report["hosting_prob"]):
        print(f"  {sname}：{paint(status, scenario_color(status))} — {reason}")
    print("─" * 56)
    loc = " · ".join(x for x in (report["country"], report["region"], report["city"]) if x and x != "-")
    lat, lon = report["latitude"], report["longitude"]
    rows = [
        ("位置", loc or "-"),
        ("邮编", report["zip"]),
        ("时区", report["timezone"]),
        ("运营商", report["isp"]),
        ("组织", report["org"]),
        ("ASN", report["asn"]),
        ("经纬度", f"{lat}, {lon}" if lat is not None and lon is not None else "-"),
        ("类型", ip_type_text(report["is_proxy"], report["is_hosting"],
                              report["is_mobile"], report["is_datacenter"])),
        ("代理", "是" if report["is_proxy"] else "否"),
        ("机房", "是" if report["is_hosting"] else "否"),
        ("移动网络", "是" if report["is_mobile"] else "否"),
        ("检测时间", report["checked_at"]),
    ]
    for k, v in rows:
        print(f"  {k}：{v}")
    # 旧版 100 分起扣评分：只留一行 legacy 参考
    deductions = report["_deductions"]
    if deductions:
        detail = "、".join(f"{t} −{p}" for t, p in deductions)
        print(f"  旧版评分（参考）：{report['score']} 分（{detail}）")
    else:
        print(f"  旧版评分（参考）：{report['score']} 分（无扣分）")
    print("─" * 56)
    print(f"建议：{advice}")
    print("概率为估算值：依据检测信号综合判断，仅供参考。")
    for w in warnings:
        print(f"提醒：{w}（另一接口的数据仍可用）")
    print("─" * 56)
    print("本项目为乐何原创，仅供学习交流使用，禁止商业用途。")
    print("使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。")
    print()


def _status_label(status: str) -> str:
    return {"ok": "可达", "restricted": "受限", "timeout": "超时",
            "failed": "失败"}.get(status, status)


def show_connectivity(results, latency, round_no=None):
    print("══ 网络连通性 ══")
    print("每站测 3 轮取中位数；“受限”是服务器回了但拒绝或拦截，不是网络不通；"
          "“超时”是没有回音。")
    total_ok = sum(1 for r in results if r["status"] in ("ok", "restricted"))
    # Hero 摘要行（与 iOS 首页 hero 的 X/44 大数字 + 徽标对应）
    badge = f"第 {round_no} 轮 · 实时检测中" if round_no else "测试完成"
    print(f"🌍 可达 {total_ok}/{len(results)}  ·  {badge}")
    print(f"总计：可达 {total_ok}/{len(results)}")
    for region in REGION_ORDER:
        group = [r for r in results if r["region"] == region]
        done = [r for r in group if r["status"] in ("ok", "restricted")]
        meds = [r["median"] for r in done if r["median"] is not None]
        avg = f"{sum(meds) // len(meds)}ms" if meds else "-"
        print(f"── {region}：可达 {len(done)}/{len(group)} · 平均 {avg} ──")
        for r in group:
            if r["status"] == "timeout":
                print(f"  {r['name']:<10} {r['id']:<18} 超时")
            elif r["status"] == "restricted":
                ms = f"{r['median']}ms" if r["median"] is not None else "-"
                print(f"  {r['name']:<10} {r['id']:<18} 受限 {ms}")
            else:
                ms = f"{r['median']}ms" if r["median"] is not None else "-"
                print(f"  {r['name']:<10} {r['id']:<18} {ms}")
    print("── 全球延迟（HTTP 请求耗时（含 DNS 与建连），每站 3 轮 GET Range 取最快）──")
    for t in latency:
        if t["status"] in ("ok", "restricted") and t["ms"] is not None:
            print(f"  {t['name']:<8} {t['region']:<6} {t['ms']}ms（{latency_grade(t['ms'])}）")
        else:
            print(f"  {t['name']:<8} {t['region']:<6} {_status_label(t['status'])}")
    print()


def show_ai_risk(assessments):
    print("══ AI 风险检测 ══")
    print("分数是本机评估分，由纯度概率推导，不是 Claude / OpenAI 的官方分数；"
          "端点状态是实测结果。")
    for a in assessments:
        score = f"{a['score']} 分" if a["score"] is not None else "无法评估"
        print(f"── {a['service']}：{score} · {a['level']} ──")
        for ep in a["endpoints"]:
            flag = " [人机验证]" if ep["challenged"] else ""
            if ep["status"] in ("ok", "restricted") and ep["ms"] is not None:
                print(f"  {ep['name']:<14} {_status_label(ep['status'])} "
                      f"{ep['ms']}ms（HTTP {ep['code']}）{flag}")
            else:
                print(f"  {ep['name']:<14} {_status_label(ep['status'])}{flag}")
        print(f"  {a['advice']}")
    print()


def show_deep(deep, report):
    print("══ IP 深度查询 ══")
    print("全部是本机实测或公开免费接口返回的数据；做不出的项显示“暂不支持”，不编造结果。")
    print("── 多源比对（三个源口径不一致时，结论仍以首页的统一判断为准）──")
    print(f"  {'字段':<6} {'ipwho.is':<22} {'ip-api.com':<22} ipinfo.io")
    for field, who_v, api_v, info_v in deep["comparison"]:
        vals = [v for v in (who_v, api_v, info_v) if v != "-"]
        mark = "" if not vals or all(v == vals[0] for v in vals) else "  ← 不一致"
        print(f"  {field:<6} {who_v:<22} {api_v:<22} {info_v}{mark}")
    print("── 人机流量（启发式判断，仅供参考）──")
    print(f"  {deep['traffic']}：机房/代理出口常被用于自动化流量，"
          "住宅出口更像真人使用。")
    print(f"  本机 VPN 隧道接口：{'已开启' if deep['vpn'] else '未开启'}"
          f"（tun/tap/ppp/wg 接口）")
    print(f"  本机代理配置：{'已配置' if deep['proxy_on'] else '未配置'}"
          "（http_proxy 等环境变量）")
    print("── 端口探测（出站连通性）──")
    for host, port, label, is_open, ms in deep["ports"]:
        if is_open:
            print(f"  {host}:{port:<5} {label:<9} 通 {ms}ms")
        else:
            print(f"  {host}:{port:<5} {label:<9} 不通")
    print("── 滥用与黑名单（公开 DNSBL；查不到不代表绝对干净）──")
    for label, result in deep["dnsbl"]:
        print(f"  {label:<16} {'已收录' if result == 'listed' else '未收录' if result == 'clean' else '暂不支持'}")
    dns = deep["dns"]
    print("── DNS 泄露检测 ──")
    print(f"  DNS 解析器：{dns['resolver_ip'] or '暂不支持'}")
    print(f"  解析器归属：{dns['resolver_geo'] or '暂不支持'}")
    if dns["consistent"] is None:
        print("  系统与 DoH 解析一致：暂不支持")
    else:
        print(f"  系统与 DoH 解析一致：{'一致' if dns['consistent'] else '不一致'}"
              f"（系统：{', '.join(dns['sys_ips']) or '-'}；"
              f"DoH：{', '.join(dns['doh_ips']) or '-'}）")
    print(f"  结论：{dns['verdict']}")
    stun = deep["stun"]
    print("── WebRTC UDP 出口（STUN）──")
    for r in stun["results"]:
        if r["mapped"]:
            print(f"  {r['server']:<22} {r['mapped']}（{r['ms']}ms）")
        else:
            print(f"  {r['server']:<22} UDP 不通")
    print(f"  结论：{stun['verdict']}")
    cf = deep["cloudflare"]
    print("── Cloudflare 检测 ──")
    if cf:
        print(f"  CF 看到的出口 IP：{cf['ip']}")
        print(f"  命中节点：{cf['colo']}（{cf['colo_city']}）· 节点地区：{cf['loc']}")
        print(f"  WARP：{'已开启' if cf['warp'] not in ('off', '-') else '未开启'}"
              f"  协议：HTTP/{cf['http']} TLS {cf['tls']}  延迟：{cf['ms']}ms")
        if cf["ip"] != report["ip"]:
            print("  CF 看到的出口 IP 与本机出口不一致，说明 Cloudflare 流量走了分流。")
    else:
        print("  暂不支持")
    rdap = deep["rdap"]
    print("── 注册信息（RDAP）──")
    if rdap:
        print(f"  网段：{rdap['cidr']}")
        print(f"  注册机构：{rdap['org']}")
        print(f"  注册国家：{rdap['country']}")
        print(f"  滥用联系：{rdap['abuse'] or '-'}")
    else:
        print("  暂不支持")
    print()


def is_valid_ip(s: str) -> bool:
    try:
        ipaddress.ip_address(s)
        return True
    except ValueError:
        return False


# ---------------------------------------------------------------- 实时监测（与 iOS 进界面自动实时测对应）
def run_watch(args) -> int:
    """--watch：持续监测。目标 IP 每 60 秒静默刷新一次（失败保留上次结果、
    只写一行内联提示、不退出、不弹错），连通性 44 站每轮重测、hero 行实时更新；
    AI 风险与深度查询只在第 1 轮跑（避免每轮重复慢测）。Ctrl+C 停止。"""
    interval = max(10, args.watch_interval)
    target = "本机 IP" if not args.ip else args.ip
    print(f"实时监测中：{target}（每 {interval} 秒刷新一次，Ctrl+C 停止）")
    report = None
    round_no = 0
    try:
        while True:
            round_no += 1
            print(f"\n── 第 {round_no} 轮 · {datetime.now():%H:%M:%S} ──")
            try:
                report, warnings, breakdown = fetch_report(args.ip)
                show_report(report, warnings)
                add_to_history(report)
            except RuntimeError as e:
                # 自动检测失败：不退出、不清上次结果，只写内联状态，下轮再重试
                print(f"自动检测失败，保留上次结果，下轮重试：{e}")
                if report is None:
                    print("还没有可用的检测结果，本轮跳过 AI 风险与深度查询。")
            if args.connectivity or args.full:
                print("正在测连通性（44 站 × 3 轮 + 全球延迟 13 站）…")
                results, latency = run_connectivity()
                show_connectivity(results, latency, round_no=round_no)
            if round_no == 1 and report is not None:
                if args.ai_risk or args.full:
                    print("正在测 AI 风险（Claude 2 端点 + GPT 4 端点）…")
                    show_ai_risk(run_ai_risk(report["purity"]))
                if args.deep or args.full:
                    print("正在做深度查询（端口 / 黑名单 / DNS / STUN / CF / RDAP）…")
                    show_deep(run_deep(report, breakdown), report)
            if args.copy and report is not None:
                copy_to_clipboard(report["ip"])
            time.sleep(interval)
    except KeyboardInterrupt:
        print("\n已停止实时监测。")
        return 0


# ---------------------------------------------------------------- 入口
def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="ippurity",
        description="IP 纯度检测 v2.0：三个概率 + 结论 + 适用场景；"
                    "另有连通性、AI 风险、深度查询。",
    )
    parser.add_argument("ip", nargs="?", help="要查询的 IP，不填则查本机 IP")
    parser.add_argument("--connectivity", action="store_true", help="加测连通性（44 站 + 全球延迟）")
    parser.add_argument("--ai-risk", action="store_true", help="加测 AI 风险（Claude / GPT 端点实测）")
    parser.add_argument("--deep", action="store_true", help="加测深度查询（比对 / 端口 / 黑名单 / DNS / STUN / CF / RDAP）")
    parser.add_argument("--full", action="store_true", help="全部都测：连通性 + AI 风险 + 深度查询")
    parser.add_argument("--history", action="store_true", help="查看历史记录（最多 20 条）")
    parser.add_argument("--clear-history", action="store_true", help="清空历史记录")
    parser.add_argument("--copy", action="store_true", help="查完把 IP 复制到剪贴板（尽力而为）")
    parser.add_argument("--watch", action="store_true",
                        help="持续监测：目标 IP 每 60 秒静默刷新 + 连通性每轮重测，Ctrl+C 停止")
    parser.add_argument("--watch-interval", type=int, default=60, metavar="秒",
                        help="--watch 的刷新间隔（默认 60 秒，最小 10 秒）")
    parser.add_argument("--version", action="version", version=f"ippurity {VERSION}")
    args = parser.parse_args(argv)

    if args.clear_history:
        clear_history()
        return 0
    if args.history:
        show_history()
        return 0

    if args.ip and not is_valid_ip(args.ip):
        print(f"错误：IP 地址格式不正确：{args.ip}", file=sys.stderr)
        return 2

    if args.full:
        args.connectivity = args.ai_risk = args.deep = True

    if args.watch:
        # --watch 默认带连通性（不带就是只刷 IP）；--full 则三项都带
        if not (args.connectivity or args.ai_risk or args.deep or args.full):
            args.connectivity = True
        return run_watch(args)

    target = "本机 IP" if not args.ip else args.ip
    print(f"正在查询 {target} …（ipwho.is + ip-api.com + ipinfo.io，超时 {TIMEOUT} 秒）")
    try:
        report, warnings, breakdown = fetch_report(args.ip)
    except RuntimeError as e:
        print(f"查询失败：{e}", file=sys.stderr)
        return 1

    show_report(report, warnings)
    add_to_history(report)

    if args.connectivity:
        print("正在测连通性（44 站 × 3 轮 + 全球延迟 13 站）…")
        results, latency = run_connectivity()
        show_connectivity(results, latency)
    if args.ai_risk:
        print("正在测 AI 风险（Claude 2 端点 + GPT 4 端点）…")
        show_ai_risk(run_ai_risk(report["purity"]))
    if args.deep:
        print("正在做深度查询（端口 / 黑名单 / DNS / STUN / CF / RDAP）…")
        show_deep(run_deep(report, breakdown), report)

    if args.copy:
        copy_to_clipboard(report["ip"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
