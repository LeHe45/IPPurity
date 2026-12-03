#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""IP 纯度检测 · Linux 命令行版

只用 Python 标准库，不依赖 requests 等第三方包。

双接口并行查询（与 iOS / 网页版同一套逻辑）：
  - ipwho.is（HTTPS）：地理、运营商、ASN
  - ip-api.com（只支持 HTTP，免费版 HTTPS 会失败）：proxy / hosting / mobile 三个布尔值
    免费版限流 45 次/分钟。

评分：100 起扣，代理 -50、机房 -40、移动 -10；
五档：纯净 >=90、良好 70-89、一般 50-69、较差 30-49、污染 <30。

用法：
    python3 ip-purity.py              查本机 IP
    python3 ip-purity.py 8.8.8.8      查指定 IP
    python3 ip-purity.py --history    看历史（最多 20 条）
    python3 ip-purity.py --clear-history   清空历史
    python3 ip-purity.py 8.8.8.8 --copy    查完把 IP 复制到剪贴板（尽力而为）
"""

import argparse
import ipaddress
import json
import shutil
import subprocess
import sys
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
from pathlib import Path

VERSION = "1.0.0"
TIMEOUT = 10  # 秒，两个接口各 10 秒超时
HISTORY_PATH = Path.home() / ".config" / "ippurity" / "history.json"
HISTORY_MAX = 20

API_FIELDS = (
    "status,message,query,country,regionName,city,zip,lat,lon,"
    "timezone,isp,org,as,proxy,hosting,mobile"
)

# 等级：(下限, 名称, ANSI 颜色, 建议) —— 与 iOS 版 IPModels.swift 完全一致
LEVELS = [
    (90, "纯净", "\033[32m", "非常干净的住宅 IP，大多数平台都会放行。"),
    (70, "良好", "\033[36m", "整体干净，个别风控严格的平台可能多一道验证。"),
    (50, "一般", "\033[33m", "有一定机房或代理特征，部分平台可能限流或弹验证。"),
    (30, "较差", "\033[38;5;208m", "机房 / 代理特征明显，很多平台会拦截或要求验证。"),
    (0, "污染", "\033[31m", "高风险 IP，建议换回干净的住宅网络后再试。"),
]
RESET = "\033[0m"
BOLD = "\033[1m"
DIM = "\033[2m"


def use_color() -> bool:
    """输出到终端时才上色，重定向到文件/管道时不输出 ANSI 码。"""
    return sys.stdout.isatty()


COLOR = use_color()


def paint(text: str, code: str) -> str:
    return f"{code}{text}{RESET}" if COLOR else text


# ---------------------------------------------------------------- 评分
def level_for(score: int):
    for minimum, name, color, advice in LEVELS:
        if score >= minimum:
            return name, color, advice
    return "污染", "\033[31m", LEVELS[-1][3]


def score_and_deductions(is_proxy: bool, is_hosting: bool, is_mobile: bool):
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


def ip_type_text(is_proxy: bool, is_hosting: bool, is_mobile: bool) -> str:
    if is_hosting:
        return "机房 / 数据中心"
    if is_mobile:
        return "移动网络"
    if is_proxy:
        return "代理出口"
    return "家庭宽带 / 住宅"


# ---------------------------------------------------------------- 查询
def fetch_json(url: str, label: str):
    """返回 (数据 dict 或 None, 错误信息或 None)。失败只记错，不抛异常。"""
    req = urllib.request.Request(url, headers={"User-Agent": "IPPurity-Linux/1.0"})
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            return json.loads(resp.read().decode("utf-8", "replace")), None
    except urllib.error.HTTPError as e:
        return None, f"{label} 返回 HTTP {e.code}"
    except urllib.error.URLError as e:
        return None, f"{label} 连接失败：{e.reason}"
    except (TimeoutError, OSError) as e:
        return None, f"{label} 超时或网络错误：{e}"
    except (ValueError, UnicodeDecodeError) as e:
        return None, f"{label} 返回了无法解析的数据：{e}"


def fetch_report(ip: str | None):
    """双接口并行查，返回 (报告 dict, 错误信息列表)。"""
    who_url = f"https://ipwho.is/{ip}" if ip else "https://ipwho.is/"
    api_url = (
        f"http://ip-api.com/json/{ip}?fields={API_FIELDS}"
        if ip
        else f"http://ip-api.com/json/?fields={API_FIELDS}"
    )
    with ThreadPoolExecutor(max_workers=2) as pool:
        who_f = pool.submit(fetch_json, who_url, "ipwho.is")
        api_f = pool.submit(fetch_json, api_url, "ip-api.com")
        who, who_err = who_f.result()
        api, api_err = api_f.result()

    errors = [e for e in (who_err, api_err) if e]
    if who is None and api is None:
        raise RuntimeError("两个接口都失败了：\n  " + "\n  ".join(errors))
    if api is not None and api.get("status") == "fail":
        raise RuntimeError(f"ip-api.com 查询失败：{api.get('message') or '未知原因'}")
    if who is not None and who.get("success") is False:
        raise RuntimeError("ipwho.is 查询失败：该 IP 无数据")

    who_conn = (who or {}).get("connection") or {}
    asn = who_conn.get("asn")
    asn_text = f"AS{asn}" if asn is not None else (api or {}).get("as") or "-"
    who_tz = (who or {}).get("timezone") or {}

    is_proxy = bool((api or {}).get("proxy"))
    is_hosting = bool((api or {}).get("hosting"))
    is_mobile = bool((api or {}).get("mobile"))
    score, deductions = score_and_deductions(is_proxy, is_hosting, is_mobile)
    level_name, level_color, advice = level_for(score)

    report = {
        "ip": (who or {}).get("ip") or (api or {}).get("query") or ip or "未知",
        "country": (who or {}).get("country") or (api or {}).get("country") or "-",
        "region": (who or {}).get("region") or (api or {}).get("regionName") or "-",
        "city": (who or {}).get("city") or (api or {}).get("city") or "-",
        "zip": (who or {}).get("postal") or (api or {}).get("zip") or "-",
        "latitude": (who or {}).get("latitude") if (who or {}).get("latitude") is not None else (api or {}).get("lat"),
        "longitude": (who or {}).get("longitude") if (who or {}).get("longitude") is not None else (api or {}).get("lon"),
        "timezone": who_tz.get("id") or (api or {}).get("timezone") or "-",
        "isp": who_conn.get("isp") or (api or {}).get("isp") or "-",
        "org": who_conn.get("org") or (api or {}).get("org") or "-",
        "asn": asn_text,
        "is_proxy": is_proxy,
        "is_hosting": is_hosting,
        "is_mobile": is_mobile,
        "score": score,
        "level": level_name,
        "checked_at": datetime.now().isoformat(timespec="seconds"),
    }
    # 展示用字段不进历史文件也可以，但保留一份完整报告更方便
    report["_deductions"] = deductions
    report["_advice"] = advice
    report["_level_color"] = level_color
    return report, errors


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
    print(f"{BOLD}历史记录（{len(items)} 条，最多 {HISTORY_MAX} 条）{RESET}" if COLOR else f"历史记录（{len(items)} 条，最多 {HISTORY_MAX} 条）")
    print("─" * 52)
    for i, h in enumerate(items, 1):
        name, color, _ = level_for(int(h.get("score", 0)))
        level = paint(f"{name}", color)
        print(f"{i:>2}. {h.get('ip', '-'):>15}  {h.get('score', '-'):>3} 分  {level}  {h.get('checked_at', '')}")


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
def show_report(report, warnings):
    name, color, advice = level_for(report["score"])
    deductions = report["_deductions"]
    print()
    print(f"  {paint(str(report['score']), color + BOLD)}  {paint(name, color + BOLD)}")
    print(f"  {DIM}IP：{report['ip']}{RESET}" if COLOR else f"  IP：{report['ip']}")
    print("─" * 52)
    if deductions:
        print("扣分明细：")
        for title, pts in deductions:
            print(f"  −{pts:>2} 分  {title}")
        print(f"  100 分起扣，共扣 {100 - report['score']} 分")
    else:
        print("扣分明细：无扣分，满分 100。")
    print("─" * 52)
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
        ("类型", ip_type_text(report["is_proxy"], report["is_hosting"], report["is_mobile"])),
        ("代理", "是" if report["is_proxy"] else "否"),
        ("机房", "是" if report["is_hosting"] else "否"),
        ("移动网络", "是" if report["is_mobile"] else "否"),
        ("检测时间", report["checked_at"]),
    ]
    for k, v in rows:
        print(f"  {k}：{v}")
    print("─" * 52)
    print(f"建议：{advice}")
    for w in warnings:
        print(f"提醒：{w}（另一接口的数据仍可用）")
    print("─" * 52)
    print("本项目为乐何二次开发作品，数据来自 ipwho.is 与 ip-api.com 公开免费接口。")
    print("仅供学习交流使用，禁止商业用途；使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。")
    print()


def is_valid_ip(s: str) -> bool:
    try:
        ipaddress.ip_address(s)
        return True
    except ValueError:
        return False


# ---------------------------------------------------------------- 入口
def main(argv=None) -> int:
    parser = argparse.ArgumentParser(
        prog="ippurity",
        description="IP 纯度检测：100 分起扣，代理 -50、机房 -40、移动 -10。",
    )
    parser.add_argument("ip", nargs="?", help="要查询的 IP，不填则查本机 IP")
    parser.add_argument("--history", action="store_true", help="查看历史记录（最多 20 条）")
    parser.add_argument("--clear-history", action="store_true", help="清空历史记录")
    parser.add_argument("--copy", action="store_true", help="查完把 IP 复制到剪贴板（尽力而为）")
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

    target = "本机 IP" if not args.ip else args.ip
    print(f"正在查询 {target} …（ipwho.is + ip-api.com，超时 {TIMEOUT} 秒）")
    try:
        report, warnings = fetch_report(args.ip)
    except RuntimeError as e:
        print(f"查询失败：{e}", file=sys.stderr)
        return 1

    show_report(report, warnings)
    add_to_history(report)
    if args.copy:
        copy_to_clipboard(report["ip"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
