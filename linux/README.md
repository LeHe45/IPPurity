# IP 纯度检测 · Linux 版

命令行工具，查本机或任意 IP 的纯度。逻辑与 iOS v2.0 版、网页版完全一致。

## v2.0.0 新版逻辑

三接口并行（ipwho.is 查地理/运营商/ASN；ip-api.com 查 proxy / hosting / mobile，
失败重试一次；ipinfo.io 作第三源，用于多源比对）。ip-api.com 免费版限流 45 次/分钟。

主显示是**三个概率 + 一句话结论 + 适用场景四项**（与 iOS build-129 首页对应：
🌍 位置行 + 三概率进度条 + 可达 X/44 hero 摘要行；三列详情在终端排不下，用列表代替，
不编三列假数据；主题只有终端配色，不另设深色/浅色开关）：

- 机房概率：接口报机房 95；没报但运营商 / ASN 像云厂商 80；否则 5
- 代理概率：接口报代理 95，否则 5
- 纯度概率：代理+机房 3；代理 5；机房 10；疑似机房段 45；移动 75；干净住宅 95
- 等级只按纯度划分：纯净 ≥85、良好 60–84、一般 30–59、较差 8–29、污染 <8
- 适用场景（AI 工具 / 电商平台 / 视频流媒体 / 游戏娱乐）：每项按同一套规则给
  可用 / 慎用 / 不建议，结论、类型、场景都从同一个统一判断算，不各说各的

旧版 100 分起扣评分（代理 −50、机房 −40、移动 −10）保留为输出里的一行 legacy 参考。

## v2.0 新增检测段

| 参数 | 内容 |
| --- | --- |
| `--connectivity` | 连通性：44 站分组 HEAD 探测（中国 12 / 日本 8 / 美国 16 / 全球 8，每站 3 轮取中位数，分组可达 X/Y · 平均 Zms）+ 全球延迟 13 站（每站 3 轮 GET Range 取最快，超时 6 秒，见下） |
| `--watch` | 持续监测（与 iOS 进界面自动实时测对应）：目标 IP 每 60 秒静默刷新 + 连通性每轮重测，hero 行实时更新；自动检测失败不退出、只写一行提示；AI 风险与深度查询只在第 1 轮跑；Ctrl+C 停止。`--watch-interval 秒` 改间隔（默认 60，最小 10） |
| `--ai-risk` | AI 风险：Claude 2 端点 + GPT 4 端点（ChatGPT / OpenAI API / Codex / GitHub Copilot）GET 实测，拦截特征词检测；本机评估分由纯度概率推导（被拦截封顶 25 分，全不通则无法评估），不是官方分数 |
| `--deep` | 深度查询：多源比对（三源国家/地区/城市/ASN/运营商/经纬度并排）、18 端口 TCP 探测、DNSBL 4 zone 反查、DNS 泄露（EDNS 解析器 + 系统解析 vs DoH 一致性）、STUN UDP 出口与 TCP 出口比对、Cloudflare trace（含节点城市对照）、RDAP、人机流量启发式（机房/代理→机器、移动→混合、其余→人类，界面写明是启发式） |
| `--full` | 以上三段全部跑 |

做不出的项显示“暂不支持”，不编数据。Linux 上这几项都能做（标准库 socket / urllib / concurrent.futures），没有留空项。

## 文件

| 文件 | 说明 |
| --- | --- |
| `ip-purity.py` | 主程序，只用 Python 标准库，无第三方依赖 |
| `build.sh` | 构建脚本：装 PyInstaller → 打出单文件 `dist/ippurity` |
| `requirements.txt` | 只含 `pyinstaller`，供构建环境用 |
| `README.md` | 本文件 |
| `screenshots/linux-terminal.png` | v2.0 真实运行输出渲染的终端截图 |

## 直接跑（不用构建）

需要 Python 3.10+，不用装任何第三方包：

```bash
python3 ip-purity.py              # 查本机 IP（基础检测）
python3 ip-purity.py 8.8.8.8      # 查指定 IP
python3 ip-purity.py 8.8.8.8 --full          # 基础 + 连通性 + AI 风险 + 深度查询
python3 ip-purity.py 8.8.8.8 --connectivity  # 只加连通性
python3 ip-purity.py 8.8.8.8 --ai-risk       # 只加 AI 风险
python3 ip-purity.py 8.8.8.8 --deep          # 只加深度查询
python3 ip-purity.py --history    # 看历史（最多 20 条，显示纯度与等级）
python3 ip-purity.py --clear-history   # 清空历史
python3 ip-purity.py 8.8.8.8 --copy    # 查完把 IP 复制到剪贴板
python3 ip-purity.py --watch           # 持续监测本机 IP（60 秒一轮，Ctrl+C 停）
python3 ip-purity.py 8.8.8.8 --watch --watch-interval 30  # 持续监测指定 IP，30 秒一轮
```

全球延迟（build-129 口径，与 iOS / 网页版 / Windows 版一致）：13 站并行，
每站 3 轮 GET Range 顺序跑取最快、超时 6 秒（不走 HEAD，个别站会把 HEAD 挂起拖慢），
量的是整次 HTTP 请求耗时（含 DNS 与建连），不是纯 TCP 建连。3 轮是顺序跑不是并行——
13 站已经并行了，再并行 3 轮会把并发冲到 39 路，出口一挤反而把每轮都拖慢。

历史存在 `~/.config/ippurity/history.json`，最多 20 条，同一 IP 查多次只留最新一条。
v1.0 的旧历史（只有 100 分制分数）也能正常显示。

复制功能尽力而为：依次试 `wl-copy`（Wayland）、`xclip`、`xsel`，哪个存在用哪个；
都没有就把 IP 打印出来提示手动复制，不报错退出。

等级颜色：纯净绿、良好青、一般黄、较差橙、污染红；输出重定向到文件/管道时不带 ANSI 颜色码。
主接口超时 15 秒；连通性 HEAD 6 秒、全球延迟 GET Range 6 秒、AI 风险 GET 10 秒、端口 5 秒、RDAP 12 秒。
某个接口失败会明确报是哪个接口失败，另一个接口的数据仍可用；
主要接口都失败才退出报错，不崩溃。

## 界面截图

![Linux 版终端输出（v2.0 新 UI）：查 8.8.8.8，纯度 3% · 机房 95% · 代理 95% · 污染](screenshots/linux-terminal.png)

上图是**真实运行输出**（2026-12-05，本机实跑 `python3 ip-purity.py 8.8.8.8 --connectivity`，
输出原文逐字渲染成终端截图，等级按终端实际颜色标红）。新 UI：🌍 位置行 + 三概率进度条 +
🌍 可达 41/44 hero 摘要行；全球延迟标题写明“HTTP 请求耗时（含 DNS 与建连），
每站 3 轮 GET Range 取最快”。结果：`8.8.8.8` → 纯度 3% · 机房 95% · 代理 95% · 污染
（代理+机房），旧版评分 10 分（legacy 参考），与 v1.0 的 10 分·污染一致，
只是 v2.0 的主显示改成了三个概率。

> 截图文件在 `screenshots/linux-terminal.png`。因 GitHub MCP 只能推文本文件，
> PNG 截图需经 git / 网页端上传后才会在仓库里显示，本地
> `~/workspace/ip-purity-app/linux/screenshots/` 已有最新版。

`--full` 实测（同日同机）：连通性 39/44 可达（中国 12/12、日本 7/8、美国 13/16、全球 7/8）；
AI 风险 Claude 3 分·高风险（claude.ai 回 403 人机验证）、GPT 3 分·高风险；
深度查询：多源比对三源口径不一致（已标出）、端口 18/18 通、DNSBL 查不到（显示“暂不支持”）、
STUN UDP 不通（无法判断）、Cloudflare 命中 ORD（芝加哥）节点、RDAP 网段 8.8.8.0/24。
本机 IP 实测：纯度 45% · 机房 80% · 代理 5% · 一般（Cloudflare 出口，运营商含机房关键词）。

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
  working-directory: ip-purity-app/linux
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

- 本项目为乐何原创。
- 仅供学习交流使用，禁止商业用途。
- 使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。
