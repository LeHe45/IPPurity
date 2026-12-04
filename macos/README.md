# IP 纯度 · macOS 版 v2.0

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
macOS 桌面版，与 iPhone 版同一套逻辑、同一份源码。

## 选了哪条路

**`.xcodeproj`（手写工程）**，不是 Swift Package。

- 工程：`IPPurity-macOS.xcodeproj`（target `IPPurity-macOS`，产物 `IPPurity-macOS.app`）
- Swift 源码**不复制**：15 个 Swift 文件用相对路径引用 `../IPPurity/` 下的原文件
  （`Shared` group，`path = ../IPPurity`），只此一份，不会两份漂移。
- macOS 专属文件只放在 `macos/` 里：`Info.plist`、`IPPurity.entitlements`、
  `make-icns.sh` 生成的 `IPPurity.icns`、本 README、`PASTEBOARD-NOTE.md`。
- 已包含共享 scheme（`xcshareddata/xcschemes/IPPurity-macOS.xcscheme`），
  在全新 runner 上 `xcodebuild -scheme IPPurity-macOS` 可直接用。

## 功能（与 iOS v2.0 版一致）

四个 Tab：**检测 / 连通 / AI 风险 / 深度**。

- **检测**：本机 IP 一键检测、任意 IPv4 / IPv6 查询；三个概率直接给——
  纯度概率 / 机房概率 / 代理概率，等级、结论、适用场景（AI 工具、电商平台、
  视频流媒体、游戏娱乐）全部从这三个概率算出来，同一份结果里不会各说各话；
  检测历史最近 20 条，点一条重新检测；一键复制 IP。
  首页是新版布局：地球 hero 卡 + 纯度概览（三概率进度条）+ IP 信息 + 风险检测。
- **主题设置**：深色 / 浅色 / 跟随系统三档，默认是深色参考图样式，选了存本地、下次打开沿用。
  （底部毛玻璃标签栏是 iOS 专属，macOS 用系统标签栏。）
- **连通**：44 个平台按中国 / 日本 / 美国 / 全球分组，每站 3 轮轻量探测取中位数；
  每组标题实时显示“可达 X/Y · 平均 Zms”，可单独刷新；测完自动循环接着测（持续监测），
  数字持续更新。另有本机到全球 13 个节点的延迟列表：每站 3 轮 GET Range 取最快、
  超时 6 秒，副标题如实写“HTTP 请求耗时（含 DNS 与建连）”。
- **AI 风险**：实测 Claude（claude.ai、anthropic.com）与 ChatGPT · Codex
  （chatgpt.com、api.openai.com、chatgpt.com/codex、GitHub Copilot）端点的可达性与人机验证拦截，
  再结合本机 IP 的纯度/机房/代理信号给出本机评估分（不是官方分数）。
- **深度**：三源比对（ipwho.is / ip-api.com / ipinfo.io 并排展示，不一致时仍以首页统一结论为准）、
  出站端口探测（18 个常用端口）、DNSBL 黑名单、DNS 泄露、WebRTC UDP 出口（手写 STUN 客户端）、
  Cloudflare 检测（官方 cdn-cgi/trace 接口）、RDAP 注册信息、人机流量启发式判断。
- 做不出的项显示“暂不支持”，不编造结果。

## v2.0 build-129 UI 同步（2026-12-05）

iOS 最新版（build-129，Derek 已确认）的新 UI 与行为，macOS **不用另写代码**——
全部在共享的 `../IPPurity/` 源码里，macOS 编出来自动就是同一套：

- **首页新布局**：地球 hero 卡（地区 + 可达 X/44 大数字 + 实时/完成徽标，点一下进连通页）
  + 纯度概览（三概率进度条）+ IP 信息三列 + 风险检测两格。
- **主题设置三档**：深色 / 浅色 / 跟随系统，默认就是深色参考图样式，浅色版同样精致
  （`Theme.swift` 的两套调色板），选了存本地、下次打开沿用。
- **进界面自动实时测**：打开就开始连通 44 站循环 + 本机 IP 每 60 秒静默刷新，
  输了指定 IP 就持续测它；hero 的 X/44 从打开起就是实时数字。
  macOS 上没有 iOS 的前后台通知，切后台不停（iOS 的停/恢复分支包在 `#if os(iOS)` 内）。
- **全球延迟**：13 站并行，每站 3 轮 GET Range 取最快、超时 6 秒，
  副标题如实写“HTTP 请求耗时（含 DNS 与建连）”；44 站探测仍是 HEAD 优先、
  被拒或超时再回退 GET Range（`NetworkProbes.swift` 的 `httpConnectivityProbe`）。
- **底部单毛玻璃标签栏是 iOS 专属**：macOS 用系统标签栏
  （共享代码里的 `.toolbar(.hidden, for: .tabBar)`、毛玻璃栏、`topBackdrop` 全包在
  `#if os(iOS)` 内，macOS 不受影响）。
- **macOS 侧本次无代码改动**：只改了本 README；共享源码的 iOS-only API
  （`UIApplication` 前后台通知、`.toolbar(.hidden, for: .tabBar)`、`UIPasteboard`、
  `.keyboardType`、双参数 `onChange`、`brain.head.profile`、
  `.navigationBarTitleDisplayMode`）已逐项核对，全部在 `#if os(iOS)` / `#if os(macOS)` 分支内。

> **已继承的 iOS 侧修复（main 已有，macOS 重新编译即生效）**：自动检测失败不再弹
> 阻塞式 `.alert`——iOS 侧已改成自动检测失败只显示内联“正在检测…”、静默重试
> 3 次（退避 + 交替换源），不再往 `checker.errorMessage` 写值；`.alert` 修饰符
> 本身还在代码里，手动点“检测”失败时仍会弹（符合预期）。改动只在共享文件里，
> macOS 不用另改。

## 界面截图

> **v2.0 界面截图待更新**——本机是 Linux，没有 Mac、没有 Xcode，无法实跑截图。
> 旧的 v1.0 设计预览图已从展示区撤下，不拿旧图顶新版。等 Mac 上实编实跑后再补拍。

## 概率规则（照 iOS v2.0 版原样，不改）

不再用 100 分起扣的评分圆环。三个概率是估算值，依据检测信号综合判断，仅供参考：

- **机房概率**：机房 flag 为真取 95、运营商像云厂商取 80、否则取 5
- **代理概率**：代理为真取 95、否则取 5
- **纯度概率**：代理 → 5（代理+机房 → 3）、机房 → 10、疑似机房段 → 45、移动 → 75、干净 → 95
- 等级只按纯度划分：≥85 纯净、≥60 良好、≥30 一般、≥8 较差、否则污染

## 数据来源（免费、无需 Key）

- **ipwho.is**（HTTPS）：地理位置、运营商、ASN
- **ip-api.com**（只支持 HTTP，HTTPS 免费版会失败）：代理 / 机房 / 移动检测
- **ipinfo.io**（HTTPS）：第三源，用于多源比对
- 其余 v2.0 端点（EDNS、DoH、STUN、Cloudflare trace、RDAP、DNSBL）与 iOS 版一致，
  详见根 README 的 v2.0 一节。

三个接口并行查询，互相补全。ip-api.com 免费版限流 45 次/分钟，别连续狂点。
HTTP 例外只放行了 `ip-api.com` 这一个域名，配在 `Info.plist` 的
`NSAppTransportSecurity → NSExceptionDomains` 里（`NSExceptionAllowsInsecureHTTPLoads`），
没有用 `NSAllowsArbitraryLoads` 全放开。

## 目录结构

```text
ip-purity-app/
├── IPPurity/                        # iOS 工程与共享源码（本目录只读引用，不改）
│   ├── IPPurityApp.swift           # 入口（WindowGroup，macOS 通用）
│   ├── ContentView.swift           # 界面（4 个 Tab；iOS-only 处已用 #if os() 分支）
│   ├── Components.swift            # 概率卡片 / 详情卡片 / 按钮样式
│   ├── IPModels.swift              # 概率与五档
│   ├── IPService.swift             # 三接口并行查询
│   ├── Localization.swift          # 中英文文案
│   ├── ConnectivityService.swift   # 连通性探测
│   ├── ConnectivityView.swift      # 连通页
│   ├── DeepModels.swift            # 44 站站表 / 端口表 / DNSBL
│   ├── DeepQueryService.swift      # 深度查询
│   ├── DeepQueryView.swift         # 深度页
│   ├── AIRiskService.swift         # AI 风险探测
│   ├── AIRiskView.swift            # AI 风险页
│   ├── NetworkProbes.swift         # 端口 / DNSBL / STUN / CF trace / RDAP
│   └── Theme.swift                 # 主题（深色/浅色/跟随系统）+ 调色板 + 主题设置页
└── macos/                           # ← 本目录（macOS 专属，新增）
    ├── IPPurity-macOS.xcodeproj/
    │   ├── project.pbxproj          # 手写工程：macOS 13+，Bundle ID com.ippurity.app
    │   └── xcshareddata/xcschemes/IPPurity-macOS.xcscheme
    ├── Info.plist                   # macOS 版（ATS 例外 + CFBundleIconFile），版本 2.0 build 3
    ├── IPPurity.entitlements        # App Sandbox + 出站网络
    ├── make-icns.sh                 # 图标转换脚本（macOS 上跑）
    ├── PASTEBOARD-NOTE.md           # 跨平台合入记录（已合入）
    └── README.md                    # 本文件
```

## ✅ 跨平台合入：已完成（2026-12-05）

iOS v2.0 构建通过（run #70，提交 `14b04710`）后，macOS 合入已做完：

1. `ContentView.swift` 复制按钮：`#if os(macOS)` 用 `NSPasteboard`，
   iOS 仍用 `UIPasteboard`（文件顶部加了 `#if os(macOS) import AppKit #endif`）。
2. `ContentView.swift` 输入框：`.keyboardType` / `.autocapitalization` 只在 `#if os(iOS)` 下。
3. `Components.swift` 评分环 `.onChange`：macOS 13 用单参数版，iOS 17 用双参数版。
4. `ContentView.swift` AI 风险 Tab 图标：macOS 13 没有 `brain.head.profile`（SF Symbols 5），
   用 `brain` 替代；iOS 仍用 `brain.head.profile`。
5. 工程登记了 10 个新文件（`Localization.swift` + 8 个 v2.0 文件 + 新 UI 的 `Theme.swift`），
   按新 Swift 文件登记 pbxproj 四处的规矩：PBXBuildFile、PBXFileReference、
   Shared group、Sources 阶段；`MARKETING_VERSION` 1.0 → 2.0，
   `CURRENT_PROJECT_VERSION` 1 → 3（与 iOS Info.plist 的 2.0 build 3 对齐）。
6. 新 UI 的 `Theme.swift` 里有一处 iOS-only 修饰符
   `.navigationBarTitleDisplayMode(.inline)`，已用 `#if os(iOS)` 包住（macOS 上没有这个修饰符）。

合入方案原文见 `PASTEBOARD-NOTE.md`。

## 构建（Mac 上）

第 0 步先生成图标（`sips` / `iconutil` 只有 macOS 有，Linux 上跑不了）：

```bash
cd macos
./make-icns.sh   # 生成 ./IPPurity.icns
```

图标进 App bundle 的位置：Xcode 的 Resources 阶段把它打进
`IPPurity-macOS.app/Contents/Resources/IPPurity.icns`，
`Info.plist` 里 `CFBundleIconFile = "IPPurity"`（不带扩展名）指向它。

构建：

```bash
cd macos
# 本机调试版（自动签名，需在 Xcode 里填自己的 Team；或见下 adhoc）
xcodebuild -project IPPurity-macOS.xcodeproj -scheme IPPurity-macOS \
  -configuration Debug build

# 发布版
xcodebuild -project IPPurity-macOS.xcodeproj -scheme IPPurity-macOS \
  -configuration Release build
```

编出来是什么：`IPPurity-macOS.app`（在 DerivedData 的
`Build/Products/Release/` 下；可用
`xcodebuild -project IPPurity-macOS.xcodeproj -scheme IPPurity-macOS -showBuildSettings | grep BUILT_PRODUCTS_DIR`
查到确切路径）。

打包成可分发的归档：

```bash
xcodebuild -project IPPurity-macOS.xcodeproj -scheme IPPurity-macOS \
  -configuration Release archive -archivePath ./build/IPPurity-macOS.xcarchive
```

## 安装到设备 / 签名

- **不上架 App Store**，本机自用。
- 有 Apple 开发者账号：Xcode → Signing & Capabilities → Team 选自己的，
  自动签名（`CODE_SIGN_STYLE = Automatic`，`DEVELOPMENT_TEAM` 留空待填）。
- 没账号 / 只想本机跑：adhoc 签名即可，例如
  `xcodebuild ... build CODE_SIGN_IDENTITY="-"`，或
  `codesign --force --deep --sign - IPPurity-macOS.app`。
- **未签名 `.app` 首次打开会被 Gatekeeper 拦**：在 Finder 里右键 `.app` →
  「打开」，确认一次即可放行；之后双击正常打开。
- App Sandbox 已开启（`IPPurity.entitlements`），出站网络靠
  `com.apple.security.network.client` 放行；不发通知、不读写用户文件，
  不需要其他权限。

## GitHub runner 上的构建方式

（iOS 的 `.ipa` 交付之后再接线打包；这里先写清做法，不碰 `.github/`）

- Runner：`macos-latest`（Xcode 16，自带 `sips` / `iconutil` / `xcodebuild`）。
- 步骤：checkout → `cd macos && ./make-icns.sh` 生成 `.icns` →
  `xcodebuild -project IPPurity-macOS.xcodeproj -scheme IPPurity-macOS -configuration Release build`
  （或 `archive`），签名用 `CODE_SIGN_IDENTITY="-"` adhoc，或传
  `DEVELOPMENT_TEAM` 做自动签名。
- 不需要任何 token / 密码：构建本身不推仓库、不调 GitHub API。
- 注意：仓库的 `.github/workflows/` 里目前没有 macOS 构建任务，
  要加需走网页端（令牌写不了 workflow 文件），加完才能在 CI 上实编验证。

## 声明

- 本项目为乐何原创。
- 仅供学习交流使用，禁止商业用途。
- 使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。

（App 内页脚的同款声明在共享的 `ContentView.swift` 页脚里，macOS 版自动带上，无需另改。）

## 本地验证（这台 Linux 虚拟机上已做，2026-12-05）

- ✅ `Info.plist`、`IPPurity.entitlements`：合法 plist XML（`plistlib` 解析通过），版本 2.0 build 3
- ✅ `project.pbxproj`：大括号/圆括号平衡；15 个 Swift 文件引用路径全部真实存在；
  Sources 阶段 15 个文件、Shared group 15 个子项；10 个新文件四处登记齐全；
  ID 无重复；`MARKETING_VERSION` 2.0、`CURRENT_PROJECT_VERSION` 3（Debug/Release 各两处）
- ✅ 共享源码：无残留未分支的 iOS-only API（`UIPasteboard` / `.keyboardType` /
  `.autocapitalization` / 双参数 `onChange` / `brain.head.profile` /
  `.navigationBarTitleDisplayMode` 全部在 `#if/#else` 内，新 UI 自带的 iOS 专属
  标签栏、前后台通知、`.toolbar(.hidden, for: .tabBar)` 也已由 iOS 侧包在 `#if os(iOS)` 内）；
  `NetworkProbes.swift` 的代理检测用 `CFNetworkCopySystemProxySettings` + 字符串键，
  macOS 可用；`getifaddrs` 是 Darwin 接口，macOS 可用
- ✅ `ContentView.swift`、`Components.swift`、`Theme.swift`：按 macOS / iOS 两个分支分别算，
  大括号、圆括号都平衡
- ✅ `make-icns.sh`：`bash -n` 语法检查通过（含 macOS 检测，未在 Linux 上执行）
- ✅ `IPPurity-macOS.xcscheme`：XML 格式正确，`BlueprintIdentifier` 与
  `project.pbxproj` 的 target ID 一致
- ✅ 未改 iOS 工程文件与 `.github/`；未往任何仓库推东西；未索要 token/密码

## 未验证（预期内，需在 Mac / runner 上做）

- ❌ **实际编译**：本地没有 Xcode；工作流里也没有 macOS 构建任务，
  需走网页端加任务后在 CI 上实编验证（见上）。
- ❌ `.icns` 生成：`iconutil` 只能在 macOS 上跑，Linux 上无法生成
  `IPPurity.icns`（工程里已引用它，构建前必须先跑 `make-icns.sh`）。
- ❌ 真机运行 / 界面截图 / Gatekeeper 放行 / 沙箱下三接口实际请求：需在 Mac 上实测。
