# IP纯度查询 · 多平台

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
打开就自动查本机 IP，也可以输入任意 IPv4 / IPv6 查。

两个接口并行查询，免费、免 Key：**ipwho.is** 查地理位置、运营商、ASN；
**ip-api.com** 查代理 / 机房 / 移动网络。ip-api.com 免费版限流 45 次/分钟。

## iOS v2.0 新增（2026-12-05）

iPhone 版新增四个 Tab：**检测**（v1.1 原样保留）、**连通**、**AI 风险**、**深度**。

- **连通**：44 个平台按中国 / 日本 / 美国 / 全球分组，每站 3 轮轻量探测取中位数；
  每组标题实时显示“可达 X/Y · 平均 Zms”，可单独刷新；圆点逐轮亮起，延迟数字平滑出现，
  按延迟着色（快绿、一般黄、慢红）。另有本机到全球 13 个节点的延迟列表。
- **AI 风险**：实测 Claude（claude.ai、anthropic.com）与 ChatGPT · Codex
  （chatgpt.com、api.openai.com、chatgpt.com/codex、GitHub Copilot）端点的可达性与人机验证拦截，
  再结合本机 IP 的纯度/机房/代理信号给出本机评估分（不是官方分数）。
- **深度**：三源比对（ipwho.is / ip-api.com / ipinfo.io 并排展示，不一致时仍以首页统一结论为准）、
  出站端口探测（18 个常用端口）、DNSBL 黑名单（Spamhaus ZEN、SpamCop、Abuseat CBL、DroneBL）、
  DNS 泄露（EDNS 解析器出口 + 系统/DoH 解析一致性）、WebRTC UDP 出口（手写 STUN 客户端，
  测 stun.l.google.com 与 stun.cloudflare.com）、Cloudflare 检测（官方 cdn-cgi/trace 接口：
  命中节点、WARP、协议）、RDAP 注册信息、人机流量启发式判断。
- 做不出的项显示“暂不支持”，不编造结果：分平台出口 IP（需目标服务器回显，App 无法观测）、
  Turnstile 人机验证实测（需服务端二次校验）、自建权威 DNS 泄露全量检测（无服务端）。

数据来源（全部公开免费、免 Key）：ipwho.is、ip-api.com（含 EDNS 端点）、ipinfo.io、
Cloudflare cdn-cgi/trace、rdap.org、Cloudflare / Google DoH、Spamhaus / SpamCop /
Abuseat / DroneBL（DNSBL）、Google 与 Cloudflare 的公开 STUN 服务器。
连通性与端口探测由本机直接发起，不经过任何中转服务器。

## 哪个系统用哪个版本

| 系统 | 用哪个版本 | 文件夹 | 状态 | 怎么拿到 / 怎么跑 |
| --- | --- | --- | --- | --- |
| iPhone（iOS 17+） | iOS 版 v2.0 | [IPPurity/](IPPurity/) | 可用；检测 + 连通 + AI 风险 + 深度四个 Tab | 去 [Releases](https://github.com/LeHe45/IPPurity/releases) 下载未签名的 .ipa，自己签名安装（ESign / AltStore / 爱思助手等） |
| 任何浏览器（电脑 / 手机） | 网页版 v1.0 | [web/](web/) | 可用；评分圆环 + 扣分明细 | 自己跑：`cd web && bash start-web.sh`，打开 http://localhost:8768/（见 [web/README.md](web/README.md)） |
| Windows 10 / 11 x64 | Windows 版 v1.0 | [windows/](windows/) | 工程完成，**未实编** | 自己编：`dotnet publish`（见 [windows/README.md](windows/README.md)）；未签名 exe 首次运行点“更多信息 → 仍要运行” |
| macOS 13+ | macOS 版 | [macos/](macos/) | 工程骨架，**未实编**；3 处 iOS 专属代码待合入 | 先按 [macos/PASTEBOARD-NOTE.md](macos/PASTEBOARD-NOTE.md) 合入再编（见 [macos/README.md](macos/README.md)） |
| Linux | Linux 版 | [linux/](linux/) | 已实测 | 直接跑：`python3 ip-purity.py`（见 [linux/README.md](linux/README.md)） |
| Android | — | — | 已取消，不做 | 无下载入口 |

## 来源与致谢

- 本项目为乐何二次开发作品，源码版权归乐何所有。
- IP 查询数据来自 [ipwho.is](https://ipwho.is) 与 [ip-api.com](https://ip-api.com) 的公开免费接口，接口权利归其各自所有，特此致谢。
- 仅供学习交流使用，禁止商业用途；使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。

## 版本总览

| 版本 | 形态 | 状态（2026-12-03） | 界面逻辑 |
| --- | --- | --- | --- |
| **iOS（iPhone App）** | SwiftUI，iOS 17+ | **v2.0**，可用；未签名 .ipa，需自己签名安装 | 检测（三个概率）+ 连通 + AI 风险 + 深度 |
| **网页版** | 任何浏览器打开即用 | v1.0，代码在 `web/`，自己跑，见 `web/README.md` | 评分圆环 + 扣分明细 |
| **Windows** | .NET 8 WinForms，单文件 exe | v1.0，工程完成，**未实编**；代码在 [windows/](windows/)，说明见 [windows/README.md](windows/README.md) | 评分圆环 + 扣分明细 |
| **Linux** | Python 命令行 | 已实测；代码在 [linux/](linux/)，说明见 [linux/README.md](linux/README.md) | 命令行输出评分 + 明细 |
| **macOS** | Swift App，与 iOS 共用同一份源码 | 工程骨架；3 处 iOS 专属代码待合入，**未实编**；代码在 [macos/](macos/)，说明见 [macos/README.md](macos/README.md) | 待合入后跟 iOS v1.1（三个概率） |

> v1.1 的概率版目前只有 iOS：三个概率直接显示，不再用 100 分起扣的评分圆环。
> 网页版、Windows、macOS 仍是 v1.0 的评分逻辑（100 分起扣：代理 -50、机房 -40、移动 -10，
> 五档：纯净 ≥90、良好 70–89、一般 50–69、较差 30–49、污染 <30）。
> Android 版已取消，不做。

## 界面展示

### iOS · iPhone App（v1.1）

![iOS v1.1 界面预览：纯度概率 95% · 机房概率 5% · 代理概率 5%，适用场景四项均为可用](screenshots-new/ios-v11.png)

打开自动查本机 IP，也可以输入任意 IP 查询。v1.1 不再显示评分圆环和扣分，
改成三个概率直接给——**纯度概率 / 机房概率 / 代理概率**，等级、结论、历史里的数字
全部从这三个概率算出来，同一份结果里不会出现上面一个数、下面另一个数的情况。
界面按紧凑布局排：当前 IP 和三个概率并在同一张卡里，三个概率横着排成一列；
**适用场景**是 2×2 网格，AI 工具、电商平台、视频流媒体、游戏娱乐四类各给一个结论
（可用 / 慎用 / 不建议）加一句话原因；再往下是位置、运营商、ASN、IP 类型等 8 项详情，
和最近 20 条检测历史（默认只显示 3 条，点“展开全部”看完，点一条可重新检测）。右上角 **EN** 按钮切换中英文，
国家名会跟着语言变（日本 / Japan），界面字体全部用系统字体。

适合：要在 iPhone 上查 IP 能不能过平台风控的人——注册、登录 AI 工具、电商、看视频、
打游戏之前先看一眼这四个场景的结论。

> 上图是**界面预览（示例数据，一屏高度）**：按 `IPPurity/ContentView.swift` 的真实布局用 HTML
> 渲染截屏，文字全部取自 `Localization.swift` 的真实文案；图中 IP
>（203.0.113.45）是文档专用示例地址，位置、运营商等是配这套示例数据的展示值，
> 不是某一次真实查询的结果。旧版评分圆环预览图已过时，不再使用。
> iPhone 版是未签名的 .ipa，装机需要自己签名（ESign / AltStore / 爱思助手等）。

### 网页版 · 任何浏览器打开即用（v1.0）

![网页版实拍（手机尺寸）：本机 IPv6 检测结果 50 分 · 一般，代理扣 50 分](screenshots-new/web-mobile.png)

不用安装，跑起来后浏览器打开就能用，手机上可以“添加到主屏幕”，像 App 一样打开。
点「本机 IP」查当前网络的出口 IP，或输入任意 IP 点「检测该 IP」。
结果是一个评分圆环（0–100）加等级，下面列扣分明细和 8 项详情，历史存在浏览器本地，
点一条可重新检测。网页版是混合架构：ipwho.is 由手机浏览器直连，
ip-api.com 的代理 / 机房检测走服务端 `/api/ipapi` 代理（因为免费版 ip-api.com 不支持 HTTPS）。

适合：任何设备、不想装 App 的人；也是五个版本里唯一不用编译、不用签名的。

> 上图是 **2026-12-03 新拍的实拍图**：本机服务 `http://localhost:8768/` 上真实跑出来的
> 检测结果——本机出口 IPv6（Cloudflare 芝加哥节点）50 分 · 一般，
> 因为 ip-api.com 判定它是代理出口，扣了 50 分。图中出现的 IP 是服务器的出口地址，
> 不是某个用户的个人 IP。网页版仍是 v1.0 的评分逻辑，暂未升级到 v1.1 的概率版。
> 网页版代码在 `web/` 文件夹，自己跑：`cd web && bash start-web.sh`，打开 http://localhost:8768/，
> 详细步骤和对外公开方法见 `web/README.md`。不要用免费隧道地址当永久地址——地址每次重连会变、会限速、会断。

### Windows · 桌面版（v1.0）

![Windows 版设计预览：查 8.8.8.8，10 分 · 污染](screenshots-new/windows-preview.png)

.NET 8 WinForms 单文件 exe，双击打开就自动查本机 IP；输入框填任意 IP 点「检测该 IP」，
或按回车。界面和 iPhone 版 v1.0 相同：大圆环是纯度评分（0–100），下面有等级、
一句话建议、扣分明细、8 项详情卡片和检测历史（存到 `%APPDATA%\IPPurity\history.json`，
最近 20 条，点一条重新检测），右上角「复制」一键复制当前 IP。
首次运行被 SmartScreen 拦时点“更多信息 → 仍要运行”。

适合：Windows 电脑上想有个桌面版随手查 IP 的人。

> 上图是**设计预览图**（按 `MainForm.cs` / `ScoreRingControl.cs` 的真实代码忠实渲染：
> 600×920 单窗口、深色主题、自绘评分环、2 列×4 行详情卡片），不是真机实拍——
> 本机是 Linux，没有 Windows 也没有 .NET，不能实跑截图。图中数据是 2026-12-03 实测的
> `8.8.8.8` 真实结果（10 分 · 污染：代理 -50、机房 -40），与网页版实拍、Linux 实测一致。

### Linux · 命令行（已实测）

![Linux 版真实终端：python3 ip-purity.py 8.8.8.8，10 分 · 污染](screenshots-new/linux-terminal.png)

纯 Python 标准库写的命令行工具，不用装任何第三方包：

```bash
python3 ip-purity.py              # 查本机 IP
python3 ip-purity.py 8.8.8.8      # 查指定 IP
python3 ip-purity.py --history    # 看历史（最多 20 条）
python3 ip-purity.py --clear-history   # 清空历史
python3 ip-purity.py 8.8.8.8 --copy    # 查完把 IP 复制到剪贴板
```

输出是纯文字：先给分数和等级，再列扣分明细（代理 -50、机房 -40、移动 -10），
然后是位置、邮编、时区、运营商、组织、ASN、经纬度、IP 类型、代理 / 机房 / 移动
三项是否，最后是一句话建议。历史存在 `~/.config/ippurity/history.json`。
也可以用 `build.sh` 打成单文件可执行程序（需要 PyInstaller）。

适合：Linux 服务器、脚本里调用、终端里随手查。

> 上图是**真实终端截图**：`python3 ip-purity.py 8.8.8.8` 的实际输出，
> 10 分 · 污染（代理 -50、机房 -40），Google LLC、AS15169，与网页版、Windows 版
> 查同一个 IP 的结果一致。

### macOS · 桌面版（工程骨架）

![macOS 版设计预览：查 8.8.8.8，10 分 · 污染](screenshots-new/macos-preview.png)

原生 macOS App，与 iPhone 版共用同一份 Swift 源码（5 个 Swift 文件用相对路径引用
`../IPPurity/` 下的原文件，只此一份，不会两份漂移），工程是手写的 `.xcodeproj`，
在 Mac 上用 Xcode 打开即可构建，产物为 `IPPurity-macOS.app`。
功能与 iOS 版 v1.0 一致：本机 IP 一键检测、任意 IP 查询、评分圆环、扣分明细、
详情卡片、检测历史、一键复制。

适合：Mac 用户，用 Xcode 自己构建安装。

> 上图是**设计预览图**，不是真机实拍——本机没有 Mac，不能实跑截图。
> 图中数据是 2026-12-03 实测的 `8.8.8.8` 真实结果（10 分 · 污染），与其他版本一致。
> 目前还是工程骨架：3 处 iOS 专属代码待合入（修复方案在 `macos/PASTEBOARD-NOTE.md`），
> 合入后才能在 Mac 上实编。
> 注意：共享的 iOS 代码现已是 v1.1 概率版，上面写的评分圆环是旧版 v1.0 的描述；
> 合入后 macOS 版实际界面跟 iOS v1.1 一致。

## 数据来源与限制

- 位置、运营商、ASN 来自 **ipwho.is**（HTTPS，免费免 Key）；代理 / 机房 / 移动来自
  **ip-api.com**（免费版只有 HTTP，限流 45 次/分钟）。
- iOS v1.1 的三个概率是**估算值**：机房 flag 为真取 95、运营商像云厂商取 80、否则取 5；
  代理为真取 95、否则取 5；纯度按干净 95、移动 75、疑似机房段 45、机房 10、代理 5、
  代理+机房 3 估算。依据检测信号综合判断，仅供参考，不是实测统计。
- 检测历史只存在本机（iOS 20 条、网页版 localStorage、Windows
  `%APPDATA%\IPPurity\history.json`、Linux `~/.config/ippurity/history.json`），
  不上传到任何服务器。
