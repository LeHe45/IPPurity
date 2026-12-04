# IP 纯度 · Windows 版 v2.0

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
与 iPhone 版、网页版同一套逻辑、同一套概率口径。

## v2.0 新功能

- **三个概率**：纯度 / 机房 / 代理三个概率百分比（估算值），界面所有结论都从它们算，不会上下打架
- **一句话结论 + 等级**：等级只按纯度划分——85+ 纯净、60+ 良好、30+ 一般、8+ 较差、其余污染
- **适用场景**：AI 工具 / 电商平台 / 视频流媒体 / 游戏娱乐四项（可用 / 慎用 / 不建议）
- **连通性**：44 个平台分组实时检测（中国 12 / 日本 8 / 美国 16 / 全球 8），每站 3 轮取中位数，分组可达数与平均延迟边测边更新；另有全球延迟 13 站（每站 3 轮 GET Range 取最快、超时 6 秒，副标题如实写“HTTP 请求耗时（含 DNS 与建连）”，延迟着色 ≤150ms 绿、151–350ms 琥珀、>350ms 红）
- **新 UI（与 iOS build-129 同步，2026-12-05）**：检测页 Hero 大卡（地区 + 可达 X/44 大数字 + 实时/完成徽标，点一下进连通页）+ 三概率进度条 + IP 信息三列；主题三档（深色 / 浅色 / 跟随系统，默认深色参考图样式，浅色版同样精致，顶栏下拉切换，选了存 `%APPDATA%\IPPurity\settings.json`）；进界面自动开始实时测（本机 IP 每 60 秒静默刷新 + 连通 44 站自动循环，自动检测失败不弹框、只在状态栏写一行提示）
- **AI 风险**：Claude（2 端点）+ GPT（ChatGPT / OpenAI API / Codex / GitHub Copilot，4 端点）GET 实测，拦截特征词检测；分数写明是本机评估分（由纯度概率推导），不是官方分数；端点全不通则无法评估
- **深度查询**：多源比对（三源原始字段并排）、18 个出站端口、DNSBL 黑名单（4 个 zone）、DNS 泄露（EDNS 解析器出口 + 系统解析 vs DoH）、STUN（手写 RFC 5389，UDP 出口与 TCP 出口比对）、Cloudflare trace、RDAP 注册信息、人机流量启发式（写明是启发式）、本机 VPN / 代理配置检测
- **三源并行**：ipwho.is + ip-api.com + ipinfo.io，ip-api.com 失败重试一次；单源失败不拖垮其他源
- 旧版 100 分起扣评分保留为检测页小尺寸 legacy 展示，不再是主显示

## 界面截图

v2.0 界面截图待更新（本机无 Windows 环境可实拍）。

> 说明：v1.0 的设计预览图已从展示区撤下，不拿旧图顶新版。等有 Windows 环境实跑出 v2.0 界面后再补图。

## 使用步骤

1. 双击 `IPPurity.exe` 打开（首次运行 SmartScreen 拦就点“更多信息 → 仍要运行”，见下安装一节）。
2. 打开就**自动查本机 IP**（出口 IP），不用点；同时连通 44 站自动开始持续监测，
   首页 hero 卡的 X/44 从打开起就是实时数字。本机 IP 每 60 秒静默刷新一次，
   输了指定 IP 就持续测它；自动检测失败不弹框，只在状态栏写一行提示。
3. 想查别的 IP：在输入框填一个 IP（例如 `8.8.8.8`），点「检测该 IP」，或按回车。
4. 看结果：「检测」页是 hero 卡 + 三个概率、一句话结论、等级、适用场景、IP 信息三列、8 项详情；
   「连通」页打开就在持续监测（点「开始持续监测 / 停止监测」开关），「测全球延迟」单测 13 站；
   「AI 风险」页点「开始检测」测 Claude / GPT 端点；「深度」页点「开始深度检测」跑全部深度项。
5. 主题：顶栏右上角下拉切深色 / 浅色 / 跟随系统（跟随系统读 Windows 注册表
   `AppsUseLightTheme`，改系统主题后下次打开生效）。
6. 点「复制」复制当前 IP；点历史里的一条可重新检测。

## 设计

主题三档（与 iOS 版一致）：深色 = 参考图样式（窗口背景近黑深蓝 `#05070F`、卡片面板 `#121829`、
青→蓝渐变主按钮），默认就是这套；浅色 = 浅底 `#EDF0F6` + 白卡 + 深字，同样精致；
跟随系统读 Windows 浅色/深色模式。强调色（绿/琥珀/红/青蓝渐变）两主题共用同一套。
等级颜色：纯净 `#33D98C`、良好 `#4DCCDA`、一般 `#FFBF40`、较差 `#FF8C33`、污染 `#FF4D59`。
调色板与切换逻辑在 `ThemeSettings.cs`（`ThemePalette` / `ThemeSettings` / `ThemeApplier`），
主题选择存 `%APPDATA%\IPPurity\settings.json`。

## 概率规则（v2.0，与 iOS 版一致）

- **机房概率**：ip-api 明确报机房为 95；没报但运营商 / ASN 像是云厂商 / 机房段为 80；否则 5
- **代理概率**：ip-api 报代理为 95，否则 5
- **纯度概率**：干净住宅 95；移动网络 75；疑似机房段 45；机房 10；代理 5；代理 + 机房 3
- **统一结论**：接口明确报机房，或运营商 / ASN 出现云厂商、机房关键词（amazon、google、microsoft、azure、alibaba、aliyun、tencent、cloud、digitalocean、linode、vultr、ovh、hetzner、choopa、datacenter、data center、hosting、server、oracle、akamai、cloudflare、leaseweb、upcloud、kamatera、contabo、dedicated、colocation），即判机房
- **等级**：只按纯度划分，85+ 纯净、60+ 良好、30+ 一般、8+ 较差、其余污染
- 旧版 100 分起扣（代理 -50、机房 -40、移动 -10）已降级为 legacy 展示，仅在检测页小圆环里显示

## 数据来源（免费、无需 Key）

- **ipwho.is**（HTTPS）：地理位置、运营商、ASN
- **ip-api.com**（HTTP）：代理 / 机房 / 移动检测
- **ipinfo.io**（HTTPS）：第三源，用于多源比对

三个接口并行查询，互相补全。**注意：ip-api.com 免费版只支持 HTTP，HTTPS 会失败**，
所以代码里固定用 `http://ip-api.com/json/...`，不要改成 HTTPS。
ip-api.com 免费版限流 45 次/分钟，别连续狂点。

## 目录结构

```
windows/
  IPPurity.csproj         .NET 8 WinForms 工程（net8.0-windows、UseWindowsForms、WinExe），版本 2.0.0
  Program.cs              入口（STAThread，跑 MainForm）
  MainForm.cs             主界面：顶部搜索卡 + TabControl 四个 Tab（检测/连通/AI 风险/深度），代码搭建界面，无设计器 .resx；Hero 大卡、IP 信息三列、主题下拉、进界面自动实时测（60 秒静默刷新 + 连通自动循环）、自动检测静默通道
  ThemeSettings.cs        主题三档：调色板（深色/浅色两套）+ 设置存取（%APPDATA%/IPPurity/settings.json）+ 跟随系统（读注册表 AppsUseLightTheme）+ 全窗换色
  Models.cs               IPReport（三个概率、统一结论、等级、适用场景；旧评分保留为 legacy）、PurityLevel、IPInfoResponse、SourceBreakdown
  ApiService.cs           HttpClient 并行调 ipwho.is + ip-api.com + ipinfo.io（ip-api 失败重试一次），组装 SourceBreakdown
  NetworkProbes.cs        共用探测原语：HEAD/GET/GET Range 探测与拦截特征词、TCP 端口、STUN（RFC 5389 手写）、DNSBL 反查、系统解析 vs DoH、Cloudflare trace、EDNS、RDAP
  ConnectivityService.cs  44 站选站表 + 13 个全球延迟目标，分批并发 3 轮 HEAD 探测，分组实时统计；全球延迟每站 3 轮 GET Range 取最快、超时 6 秒
  AIRiskService.cs        Claude 2 端点 + GPT 4 端点 GET 实测，本机评估分规则（被拦截封顶 25、全不通无法评估）
  DeepQueryService.cs     多源比对、18 端口、4 个 DNSBL、DNS 泄露、STUN、Cloudflare、RDAP、人机流量启发式、VPN/代理配置检测
  HistoryStore.cs         历史存 JSON 到 %APPDATA%/IPPurity/history.json，最多 20 条
  ScoreRingControl.cs     自绘圆弧评分环（v2.0 只作小尺寸 legacy 展示）
  README.md               本文件
```

无第三方依赖，只用 .NET 8 自带库。

## 怎么编（本地，有 Windows + .NET 8 SDK）

要求：Windows 10 / 11 x64、[.NET 8 SDK](https://dotnet.microsoft.com/download/dotnet/8.0)。

```powershell
cd windows
dotnet publish -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o publish
```

编出来是什么：`publish\IPPurity.exe`，**单个 exe**，自包含 .NET 运行时，
**打开即用，不用装运行库**，也不用装别的 DLL。

## 怎么编（没有 Windows / 没有 .NET，用 GitHub Actions）

在 GitHub Actions 的 `windows-latest` runner 上跑同一条命令：

```yaml
jobs:
  build-windows:
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-dotnet@v4
        with:
          dotnet-version: '8.0.x'
      - name: Publish single-file exe
        run: dotnet publish -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -o publish
        working-directory: windows
      - uses: actions/upload-artifact@v4
        with:
          name: IPPurity-windows
          path: windows/publish/IPPurity.exe
```

跑完在 Artifacts 里下载 `IPPurity-windows`，里面就是 `IPPurity.exe`。

## 构建状态

**未实编：本机是 Linux 虚拟机，没有 .NET SDK（`dotnet` 命令不存在），也装不了 WinForms 依赖。**
本次 v2.0 代码已按 .NET 8 / WinForms 写法写完，并做了静态自查（见下），但没有跑过 `dotnet build`，
需在 Windows + .NET 8 SDK 或 GitHub Actions 的 `windows-latest` runner 上实编验证后再发。

静态自查已做的事：

- 三个概率、统一结论、等级划分、适用场景四项规则与 `IPPurity/IPModels.swift` 逐项对过
- 44 站选站表（中国 12 / 日本 8 / 美国 16 / 全球 8）与 `DeepModels.swift` 逐站对过，全球延迟 13 站、端口 18 个、DNSBL 4 个 zone、AI 端点（Claude 2 + GPT 4）均与 iOS 版一致
- 拦截特征词、机房关键词表、Cloudflare 节点城市对照表照抄 iOS 版
- `readonly` 字段重复赋值、Dock 顺序、重复控件行等写完后自查出的问题已修
- `UdpClient.SendAsync/ReceiveAsync` 的 CancellationToken 重载、`TcpClient.ConnectAsync(host, port, ct)` 均为 .NET 8 已有的 API
- 本次新增（build-129 同步）自查：四个文件大括号/圆括号平衡；`ThemeSettings.cs` 的
  `using System.Drawing / System.Windows.Forms` 已补（ImplicitUsings 不含这两项）；
  `MainForm.cs` 里主题相关的硬编码颜色已全部接到调色板（只剩渐变按钮的白字，是故意的，
  渐变按钮两主题共用同一套强调色）；新文件 `ThemeSettings.cs` 由 SDK 风格工程自动 glob，
  不用另登记；`CheckAsync` 的 `silent` 参数默认 `false`，手动调用处不用改；
  `RunConnectivityLoopAsync` 与「测全球延迟」共用同一个 `_connCts`，循环中点单测会取消
  当前轮、下一轮接着跑，不会卡死

## 装到设备上（要不要签名）

- **个人自用不用签名**：下载后双击 `IPPurity.exe` 就能跑，不需要安装、不写注册表，
  历史记录只存在 `%APPDATA%\IPPurity\history.json`。
- **未签名的 exe 首次运行 SmartScreen 可能会拦**：这是正常的（没有代码签名证书），
  点 **“更多信息” → “仍要运行”** 即可，之后就不再弹。
- 想彻底去掉 SmartScreen 提示才需要买代码签名证书签名，个人自用没必要。

## 要求

- Windows 10 / 11 x64
- 编译需要 .NET 8 SDK；运行不需要装任何运行库（自包含单文件）

## 声明

- 本项目为乐何原创。
- 仅供学习交流使用，禁止商业用途。
- 使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。
