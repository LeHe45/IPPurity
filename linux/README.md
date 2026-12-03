# IP 纯度检测 · Linux 版

> **你在 Linux 上用就跑这个。**其他系统：iPhone App → [IPPurity/](../IPPurity/)；浏览器 → [web/](../web/)；Windows → [windows/](../windows/)；macOS → [macos/](../macos/)。

命令行工具，查本机或任意 IP 的纯度。逻辑与网页版完全一致（v1.0 的 100 分起扣；iOS 版现已是 v1.1 概率版）：
双接口并行（ipwho.is 查地理/运营商/ASN；ip-api.com 查 proxy / hosting / mobile），
100 分起扣——代理 −50、机房 −40、移动 −10；五档：纯净 ≥90、良好 70–89、
一般 50–69、较差 30–49、污染 <30。ip-api.com 免费版限流 45 次/分钟。

## 文件

| 文件 | 说明 |
| --- | --- |
| `ip-purity.py` | 主程序，只用 Python 标准库（urllib / json / argparse / pathlib / datetime），无第三方依赖 |
| `build.sh` | 构建脚本：装 PyInstaller → 打出单文件 `dist/ippurity` |
| `requirements.txt` | 只含 `pyinstaller`，供构建环境用 |
| `README.md` | 本文件 |

## 直接跑（不用构建）

需要 Python 3.8+，不用装任何第三方包：

```bash
python3 ip-purity.py              # 查本机 IP
python3 ip-purity.py 8.8.8.8      # 查指定 IP
python3 ip-purity.py --history    # 看历史（最多 20 条）
python3 ip-purity.py --clear-history   # 清空历史
python3 ip-purity.py 8.8.8.8 --copy    # 查完把 IP 复制到剪贴板
```

历史存在 `~/.config/ippurity/history.json`，最多 20 条，同一 IP 查多次只留最新一条。

复制功能尽力而为：依次试 `wl-copy`（Wayland）、`xclip`、`xsel`，哪个存在用哪个；
都没有就把 IP 打印出来提示手动复制，不报错退出。

等级颜色：纯净绿、良好青、一般黄、较差橙、污染红；输出重定向到文件/管道时不带 ANSI 颜色码。
网络超时 10 秒；某个接口失败会明确报是哪个接口失败，另一个接口的数据仍可用；
两个接口都失败才退出报错，不崩溃。

## 界面截图

![Linux 版终端输出：查 8.8.8.8，10 分·污染](../screenshots-new/linux-terminal.png)

上图是**真实运行输出**（2026-12-03，本机实跑 `python3 ip-purity.py 8.8.8.8`，输出原文逐字渲染成终端截图，
分数和等级按终端实际颜色标红）。结果：`8.8.8.8` → 10 分·污染（代理 -50、机房 -40），与网页版实拍、iOS/Windows 预览图的数据一致。

## 构建（打出单文件可执行程序）

```bash
./build.sh
```

产物是 `dist/ippurity`，单文件可执行程序。构建需要联网装 PyInstaller（见 `requirements.txt`）。

### 在 GitHub Actions 的 ubuntu runner 上构建

```yaml
- uses: actions/setup-python@v5
  with:
    python-version: "3.12"
- run: ./build.sh
  working-directory: linux
- uses: actions/upload-artifact@v4
  with:
    name: ippurity-linux
    path: ip-purity-app/linux/dist/ippurity
```

## 装到设备上

**Linux 上不用签名。** 拿到 `dist/ippurity` 后：

```bash
chmod +x ippurity
sudo cp ippurity /usr/local/bin/   # 全系统可用；或 cp ippurity ~/bin/（需 ~/bin 在 PATH 里）
ippurity 8.8.8.8
```

也可以不构建，直接把 `ip-purity.py` 拷过去用 `python3 ip-purity.py` 跑，效果一样。

## 声明

- 本项目为乐何二次开发作品。
- IP 查询数据来自 ipwho.is（https://ipwho.is）与 ip-api.com（https://ip-api.com）的公开免费接口，接口权利归其各自所有，特此致谢。
- 仅供学习交流使用，禁止商业用途；使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。
