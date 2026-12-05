# IP纯度查询 · 多平台

> 新手先看 [操作指南](使用指南.md)：如何开始、如何使用。

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
打开就自动查本机 IP，也可以输入任意 IPv4 / IPv6 查。

三个接口并行查询，免费、免 Key：**ipwho.is** 查地理位置、运营商、ASN；
**ip-api.com** 查代理 / 机房 / 移动网络；**ipinfo.io** 作第三源比对。
ip-api.com 免费版限流 45 次/分钟。

## iOS v2.0 新增（2026-12-05）

iPhone 版新增四个 Tab：**检测**（首页新版布局）、**连通**、**AI 风险**、**深度**。

- **连通**：44 个平台按中国 / 日本 / 美国 / 全球分组，每站 3 轮轻量探测取最快；
  每组标题实时显示“可达 X/Y · 平均 Zms”，可单独刷新；圆点逐轮亮起，延迟数字平滑出现，
  按延迟着色（快绿、一般黄、慢红）。测完自动循环接着测（持续监测），数字持续更新，
  超时与失败分开显示。另有本机到全球 13 个节点的延迟列表。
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

> 2026-12-05 补充：连通实时循环检测与新深色 UI + 深色/浅色/跟随系统三档主题均已落地
> （默认深色参考图样式）；展示图已换成 build-133 真机实拍与各平台最新图。
>
> 2026-12-05 再补充：iOS build-129 的新 UI 与行为已同步到其余四个版本——
> 网页版、Linux 版、Windows 版的代码与 README 已更新（见各小节），macOS 版与 iOS 共用
> 同一份 Swift 源码、自动继承（见 `macos/README.md`）；四个版本都未动 iOS 工程与 .ipa。

## 哪个系统用哪个版本

| 系统 | 用哪个版本 | 文件夹 | 状态 | 怎么拿到 / 怎么跑 |
| --- | --- | --- | --- | --- |
| iPhone（iOS 17+） | iOS 版 v2.0 | [IPPurity/](IPPurity/) | 可用；检测 + 连通 + AI 风险 + 深度四个 Tab | 去 [Releases](https://github.com/LeHe45/IPPurity/releases) 下载未签名的 .ipa，自己签名安装（ESign / AltStore / 爱思助手等） |
| 任何浏览器（电脑 / 手机） | 网页版 v2.0 | [web/](web/) | 可用；四个 Tab，检测（hero 卡 + 三概率 + 主题三档 + 底部毛玻璃标签栏）+ 连通（进界面自动持续监测）+ AI 风险 + 深度 | 自己跑：`cd web && bash start-web.sh`，打开 http://localhost:8768/（见 [web/README.md](web/README.md)） |
| Windows 10 / 11 x64 | Windows 版 v2.0 | [windows/](windows/) | 代码完成，**未实编**；四个 Tab，检测（hero 卡 + 三概率 + 主题三档）+ 连通（自动循环）+ AI 风险 + 深度 | 自己编：`dotnet publish`（见 [windows/README.md](windows/README.md)）；未签名 exe 首次运行点“更多信息 → 仍要运行” |
| macOS 13+ | macOS 版 v2.0 | [macos/](macos/) | 代码已合入（与 iOS 同源，build-129 新 UI 自动继承），**未实编**；四个 Tab | 先跑 `make-icns.sh` 生成图标再编（见 [macos/README.md](macos/README.md)） |
| Linux | Linux 版 v2.0 | [linux/](linux/) | 已实测；Python 3.10+；三概率进度条 + 可达 X/44 hero 行 + `--watch` 持续监测 | 直接跑：`python3 ip-purity.py`（见 [linux/README.md](linux/README.md)） |
| Android | — | — | 已取消，不做 | 无下载入口 |

## 来源与致谢

- 本项目为乐何二次开发作品，源码版权归乐何所有。
- IP 查询数据来自 [ipwho.is](https://ipwho.is)、[ip-api.com](https://ip-api.com)、
  [ipinfo.io](https://ipinfo.io) 的公开免费接口，接口权利归其各自所有，特此致谢。
- 仅供学习交流使用，禁止商业用途；使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。

## 版本总览

| 版本 | 形态 | 状态（2026-12-05） | 界面逻辑 |
| --- | --- | --- | --- |
| **iOS（iPhone App）** | SwiftUI，iOS 17+ | **v2.0**，可用；未签名 .ipa，需自己签名安装 | 检测（三个概率）+ 连通 + AI 风险 + 深度 |
| **网页版** | 任何浏览器打开即用 | **v2.0**，代码在 `web/`，自己跑，见 `web/README.md`；新 UI（hero 卡 + 主题三档 + 底部毛玻璃标签栏 + 自动实时测）已同步，截图已换新 | 检测（hero 卡 + 三个概率）+ 连通 + AI 风险 + 深度 |
| **Windows** | .NET 8 WinForms，单文件 exe | **v2.0**，代码完成，**未实编**；代码在 [windows/](windows/)，说明见 [windows/README.md](windows/README.md)；新 UI（hero 卡 + 主题三档 + 自动实时测）已同步 | 检测（hero 卡 + 三个概率）+ 连通 + AI 风险 + 深度 |
| **Linux** | Python 命令行 | **v2.0**，已实测；代码在 [linux/](linux/)，说明见 [linux/README.md](linux/README.md)；新 UI（概率进度条 + 可达 X/44 hero 行 + `--watch`）已同步，截图已换新 | 命令行输出三个概率 + 连通 + AI 风险 + 深度 |
| **macOS** | Swift App，与 iOS 共用同一份源码 | **v2.0**，跨平台合入已完成，**未实编**；代码在 [macos/](macos/)，说明见 [macos/README.md](macos/README.md)；build-129 新 UI 由共享源码自动继承 | 检测（hero 卡 + 三个概率）+ 连通 + AI 风险 + 深度 |

> v2.0 起所有版本都用三个概率作主显示，不再用 100 分起扣的评分圆环
> （旧版 100 分只在部分版本下方留一行小字参考）。
> 三个概率是估算值：机房 flag 为真取 95、运营商像云厂商取 80、否则取 5；
> 代理为真取 95、否则取 5；纯度按干净 95、移动 75、疑似机房段 45、机房 10、代理 5、
> 代理+机房 3 估算。等级只按纯度划分：≥85 纯净、≥60 良好、≥30 一般、≥8 较差、否则污染。
> Android 版已取消，不做。

## 界面展示

### iOS · iPhone App（v2.0）

![iOS v2.0 真机实拍（build-133）：检测页新深色 UI，单毛玻璃标签栏，进界面自动实时检测中](screenshots-new/ios-home-v20.jpg)

> 上图是 **2026-12-05 真机实拍（build-133）**：新深色 UI、单毛玻璃标签栏、进界面自动实时检测（第 1 轮，7/44）；本机 IP 日本·Tokyo，纯度 10% · 机房 95% · 代理 5%。刚开启不再弹“查询失败”弹窗（build-133 已修：自动检测失败只静默重试、不弹窗）。

打开自动查本机 IP，也可以输入任意 IP 查询。v2.0 是四个 Tab：**检测**（三个概率直接给——
**纯度概率 / 机房概率 / 代理概率**，等级、结论、历史里的数字全部从这三个概率算出来，
同一份结果里不会出现上面一个数、下面另一个数的情况）、**连通**（44 站分组实时循环测试）、
**AI 风险**（Claude / GPT 端点实测 + 本机评估分）、**深度**（三源比对、端口、DNSBL、
DNS 泄露、WebRTC、Cloudflare、RDAP）。检测页是新版布局：地球 hero 卡 + 纯度概览
（三概率进度条）+ IP 信息 + 风险检测；主题设置有深色 / 浅色 / 跟随系统三档，
默认是深色参考图样式，选了存本地、下次打开沿用。

适合：要在 iPhone 上查 IP 能不能过平台风控的人——注册、登录 AI 工具、电商、看视频、
打游戏之前先看一眼这四个场景的结论。

> iPhone 版是未签名的 .ipa，装机需要自己签名（ESign / AltStore / 爱思助手等）。

### 网页版 · 任何浏览器打开即用（v2.0）

![网页版 v2.0 实拍（手机尺寸）：检测页新 UI，hero 卡 + 三概率，查 8.8.8.8，hero 可达 43/44，纯度 3% · 机房 95% · 代理 95% · 污染](web/screenshots/web-mobile.png)

![网页版 v2.0 实拍（桌面尺寸）：连通页新 UI，中国组 12/12 可达](web/screenshots/web-desktop.png)

不用安装，跑起来后浏览器打开就能用，手机上可以“添加到主屏幕”，像 App 一样打开。
点「本机 IP」查当前网络的出口 IP，或输入任意 IP 点「检测该 IP」。
v2.0 是四个 Tab：**检测**（hero 卡：地区 + 可达 X/44 大数字 + 实时/完成徽标，点一下进连通页；
三个概率 + 等级 + 一句话结论 + 适用场景四项 + IP 信息三列 + 风险检测两格 + 8 项详情，
旧版 100 分只在下方留一行小字参考；主题深色 / 浅色 / 跟随系统三档，底部毛玻璃标签栏）、
**连通**（44 站分组，每站 3 轮 GET Range 取最快，分组标题实时显示“可达 X/Y · 平均 Zms · 第 N 轮”，
打开就自动持续监测，数字持续更新；全球延迟 13 站每站 3 轮 GET 取最快、超时 6 秒）、
**AI 风险**（Claude 2 端点 + GPT 4 端点逐个 GET，分数是本机评估分）、
**深度**（三源比对、DNSBL、DNS 泄露、WebRTC 出口、Cloudflare、RDAP、人机流量启发式；
端口探测与 VPN/代理配置在浏览器里做不了，写“暂不支持”）。历史存在浏览器本地，
点一条可重新检测。网页版是混合架构：ipwho.is、ipinfo.io 由浏览器直连，
ip-api.com 的代理 / 机房检测与 EDNS、Cloudflare trace、RDAP 走服务端 `/api/*` 代理。

适合：任何设备、不想装 App 的人；也是五个版本里唯一不用编译、不用签名的。

> 上图是 **2026-12-05 新拍的 v2.0 新 UI 实拍图**（`web/screenshots/`，旧的 v2.0 图还在
> `screenshots-new/` 里）：真实页面代码渲染，查的是 `8.8.8.8`——
> 纯度 3% · 机房 95% · 代理 95% · 污染，连通页中国组 12/12 可达。
> 拍摄说明：这台沙箱里的无头浏览器连不上外网，拍之前用 curl / Python 实测了同一份真实数据
> （44 站×3 轮 HEAD、13 站全球延迟每站 3 轮 GET Range 取最快、6 个 AI 端点、三源 JSON，
> 全部成功，存进 `web/screenshots/data-2026-12-05.json`），注入临时 fetch 桩后由真实页面渲染；
> `/api/*` 四路不走桩，仍由本机真实服务返回；图中延迟偏高是沙箱出口代理的实测值，
> 真实手机上会正常得多。
> 网页版代码在 `web/` 文件夹，自己跑：`cd web && bash start-web.sh`，打开 http://localhost:8768/，
> 详细步骤和对外公开方法见 `web/README.md`。不要用免费隧道地址当永久地址——地址每次重连会变、会限速、会断；
> 公网隧道当前已断，重跑 `bash start-tunnel.sh` 可恢复。

### Windows · 桌面版（v2.0）

> **v2.0 界面截图待更新**——本机是 Linux，没有 Windows 也没有 .NET，不能实跑截图。
> 旧的 v1.0 设计预览图已从展示区撤下，不拿旧图顶新版。等有 Windows 环境实跑出 v2.0 界面后再补图。

.NET 8 WinForms 单文件 exe，双击打开就自动查本机 IP；输入框填任意 IP 点「检测该 IP」，
或按回车。v2.0 是四个 Tab：**检测**（Hero 大卡：地区 + 可达 X/44 大数字 + 实时/完成徽标，
点一下进连通页；三个概率条 + 一句话结论 + 适用场景四项 + IP 信息三列，
旧评分圆环保留为 150px 小尺寸 legacy 展示，注明以三个概率为准）、**连通**（44 站分组，
打开就自动持续监测，分组实时显示可达数与平均延迟；全球延迟 13 站每站 3 轮 GET Range 取最快）、
**AI 风险**（端点逐个亮，分数标明本机评估分）、
**深度**（多源比对、18 端口、DNSBL、DNS 泄露、STUN、Cloudflare、RDAP）。
主题三档（深色 / 浅色 / 跟随系统，默认深色参考图样式，顶栏下拉切换，选了存本地）、
检测历史（存到 `%APPDATA%\IPPurity\history.json`，最近 20 条，点一条重新检测）、
右上角「复制」一键复制当前 IP。首次运行被 SmartScreen 拦时点“更多信息 → 仍要运行”。

适合：Windows 电脑上想有个桌面版随手查 IP 的人。

> Windows 版代码已完成但**未实编**（本机无 .NET SDK），需在 Windows + .NET 8 SDK
> 或 GitHub Actions `windows-latest` 上跑 `dotnet publish` 验证后再发。

### Linux · 命令行（v2.0，已实测）

![Linux 版 v2.0 新 UI 真实终端：python3 ip-purity.py 8.8.8.8 --connectivity，纯度 3% · 机房 95% · 代理 95% · 污染](linux/screenshots/linux-terminal.png)

纯 Python 标准库写的命令行工具，不用装任何第三方包（Python 3.10+）：

```bash
python3 ip-purity.py              # 查本机 IP
python3 ip-purity.py 8.8.8.8      # 查指定 IP
python3 ip-purity.py 8.8.8.8 --full   # 基础 + 连通性 + AI 风险 + 深度
python3 ip-purity.py --connectivity   # 只加测连通性（44 站 + 全球延迟）
python3 ip-purity.py --ai-risk       # 只加测 AI 风险
python3 ip-purity.py --deep          # 只加测深度查询
python3 ip-purity.py --watch         # 持续监测：目标 IP 每 60 秒静默刷新 + 连通性每轮重测，Ctrl+C 停
python3 ip-purity.py --history    # 看历史（最多 20 条）
python3 ip-purity.py --clear-history   # 清空历史
python3 ip-purity.py 8.8.8.8 --copy    # 查完把 IP 复制到剪贴板
```

输出是纯文字：先给 🌍 位置行 + 三概率进度条 + 可达 X/44 hero 摘要行，再给一句话结论
和适用场景四项，然后是位置、邮编、时区、运营商、组织、ASN、经纬度、IP 类型、
代理 / 机房 / 移动三项是否，最后是一句话建议；旧版 100 分只留一行小字参考。
全球延迟每站 3 轮 GET Range 取最快、超时 6 秒。历史存在 `~/.config/ippurity/history.json`。
也可以用 `build.sh` 打成单文件可执行程序（需要 PyInstaller）。

适合：Linux 服务器、脚本里调用、终端里随手查。

> 上图是**真实终端截图**（`linux/screenshots/`，旧的 v2.0 图还在 `screenshots-new/` 里）：
> `python3 ip-purity.py 8.8.8.8 --connectivity` 的实际输出，
> 纯度 3% · 机房 95% · 代理 95% · 污染（Google LLC、AS15169），
> 与网页版查同一个 IP 的结果一致。

### macOS · 桌面版（v2.0）

> **v2.0 界面截图待更新**——本机没有 Mac，没有 Xcode，不能实跑截图。
> 旧的 v1.0 设计预览图已从展示区撤下，不拿旧图顶新版。等 Mac 上实编实跑后再补拍。

原生 macOS App，与 iPhone 版共用同一份 Swift 源码（15 个 Swift 文件用相对路径引用
`../IPPurity/` 下的原文件，只此一份，不会两份漂移），工程是手写的 `.xcodeproj`，
在 Mac 上用 Xcode 打开即可构建，产物为 `IPPurity-macOS.app`。
功能与 iOS 版 v2.0 一致：四个 Tab（检测 / 连通 / AI 风险 / 深度）、本机 IP 一键检测、
任意 IP 查询、三个概率、适用场景、检测历史、一键复制（macOS 用 NSPasteboard）。
iOS build-129 的新 UI（hero 卡、主题三档、自动实时测、全球延迟 3 轮 GET Range 取最快）
由共享源码自动继承，macOS 侧不用另写代码（底部毛玻璃标签栏是 iOS 专属，
macOS 用系统标签栏；详见 `macos/README.md`）。
跨平台合入已完成（粘贴板、输入框修饰符、`onChange`、AI Tab 图标四处，见
`macos/PASTEBOARD-NOTE.md`），版本 2.0 build 3。

适合：Mac 用户，用 Xcode 自己构建安装。

> macOS 版**未实编**（本机无 Xcode，工作流里也无 macOS 构建任务，需走网页端加任务后
> 在 CI 上实编验证）；`.icns` 图标需在 Mac 上跑 `make-icns.sh` 生成。

## 数据来源与限制

- 位置、运营商、ASN 来自 **ipwho.is**（HTTPS，免费免 Key）；代理 / 机房 / 移动来自
  **ip-api.com**（免费版只有 HTTP，限流 45 次/分钟）；第三源 **ipinfo.io**（HTTPS）
  用于多源比对。
- v2.0 的三个概率是**估算值**：机房 flag 为真取 95、运营商像云厂商取 80、否则取 5；
  代理为真取 95、否则取 5；纯度按干净 95、移动 75、疑似机房段 45、机房 10、代理 5、
  代理+机房 3 估算。依据检测信号综合判断，仅供参考，不是实测统计。
- 检测历史只存在本机（iOS 20 条、网页版 localStorage、Windows
  `%APPDATA%\IPPurity\history.json`、Linux `~/.config/ippurity/history.json`），
  不上传到任何服务器。
