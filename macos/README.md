# IP 纯度 · macOS 版

> **你在 Mac 上用就跑这个（目前是工程骨架，见下文“重要已知问题”）。**其他系统：iPhone App → [IPPurity/](../IPPurity/)；浏览器 → [web/](../web/)；Windows → [windows/](../windows/)；Linux → [linux/](../linux/)。

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
macOS 桌面版，与 iPhone 版同一套逻辑、同一份源码。

## 选了哪条路

**`.xcodeproj`（手写工程）**，不是 Swift Package。

- 工程：`IPPurity-macOS.xcodeproj`（target `IPPurity-macOS`，产物 `IPPurity-macOS.app`）
- Swift 源码**不复制**：5 个 Swift 文件用相对路径引用 `../IPPurity/` 下的原文件
  （`Shared` group，`path = ../IPPurity`），只此一份，不会两份漂移。
- macOS 专属文件只放在 `macos/` 里：`Info.plist`、`IPPurity.entitlements`、
  `make-icns.sh` 生成的 `IPPurity.icns`、本 README、`PASTEBOARD-NOTE.md`。
- 已包含共享 scheme（`xcshareddata/xcschemes/IPPurity-macOS.xcscheme`），
  在全新 runner 上 `xcodebuild -scheme IPPurity-macOS` 可直接用。

## 功能（与 iOS 版一致）

- **本机 IP 一键检测**：打开自动查当前网络的出口 IP
- **任意 IP 查询**：输入 IPv4 / IPv6 地址查纯度
- **纯度评分 0–100**：大圆环动画展示，五档——纯净 / 良好 / 一般 / 较差 / 污染
- **扣分明细**：代理 -50、机房 -40、移动网络 -10，每一项都列出来
- **详情卡片**：位置、运营商、ASN、IP 类型、代理/VPN、机房、时区、经纬度
- **检测历史**：最近 20 条自动保存，点一下重新检测
- **一键复制 IP**

## 界面截图

![macOS 版界面：查 8.8.8.8，10 分·污染](../screenshots-new/macos-preview.png)

上图是**设计预览图**（与 iOS 版同一份 `ContentView.swift` / `Components.swift`，按真实代码忠实渲染：
深色磨砂玻璃、四色光晕、评分圆环带刻度盘、卡片式扣分与详情；窗口加了 macOS 标题栏和红黄绿按钮），
不是真机实拍——本机是 Linux，没有 Xcode 也没有 Mac。图中数据是 2026-12-03 实测的 `8.8.8.8` 真实结果
（10 分·污染：代理 -50、机房 -40），与网页版实拍、Linux 实测一致。

## 纯度评分规则（照 iOS 版原样，不改）

100 分起扣：

| 特征 | 扣分 |
| --- | --- |
| 代理 / VPN / Tor 出口 | -50 |
| 机房 / 数据中心 IP | -40 |
| 移动蜂窝网络 | -10 |

等级：≥90 纯净，70–89 良好，50–69 一般，30–49 较差，<30 污染。

## 数据来源（免费、无需 Key）

- **ipwho.is**（HTTPS）：地理位置、运营商、ASN
  - 本机：`GET https://ipwho.is/`
  - 指定 IP：`GET https://ipwho.is/{ip}`
- **ip-api.com**（只支持 HTTP，HTTPS 免费版会失败）：代理 / 机房 / 移动检测
  - 本机：`GET http://ip-api.com/json/?fields=status,message,query,country,regionName,city,zip,lat,lon,timezone,isp,org,as,proxy,hosting,mobile`
  - 指定 IP：`GET http://ip-api.com/json/{ip}?fields=...`（同上）

两个接口并行查询，互相补全。ip-api.com 免费版限流 45 次/分钟，别连续狂点。
HTTP 例外只放行了 `ip-api.com` 这一个域名，配在 `Info.plist` 的
`NSAppTransportSecurity → NSExceptionDomains` 里（`NSExceptionAllowsInsecureHTTPLoads`），
没有用 `NSAllowsArbitraryLoads` 全放开。

## 目录结构

```text
ip-purity-app/
├── IPPurity/                        # iOS 工程与共享源码（本目录只读引用，不改）
│   ├── IPPurityApp.swift           # 入口（WindowGroup，macOS 通用）
│   ├── ContentView.swift           # 界面（⚠️ 有一处 iOS-only，见下）
│   ├── Components.swift            # 评分圆环 / 详情卡片 / 按钮样式
│   ├── IPModels.swift              # 评分与五档
│   └── IPService.swift             # 双接口并行查询
└── macos/                           # ← 本目录（macOS 专属，新增）
    ├── IPPurity-macOS.xcodeproj/
    │   ├── project.pbxproj          # 手写工程：macOS 13+，Bundle ID com.ippurity.app
    │   └── xcshareddata/xcschemes/IPPurity-macOS.xcscheme
    ├── Info.plist                   # macOS 版（ATS 例外 + CFBundleIconFile）
    ├── IPPurity.entitlements        # App Sandbox + 出站网络
    ├── make-icns.sh                 # 图标转换脚本（macOS 上跑）
    ├── PASTEBOARD-NOTE.md           # ⚠️ 粘贴板阻塞点与合入方案
    └── README.md                    # 本文件
```

## ⚠️ 重要已知问题：今天还编不过

`ContentView.swift` 的复制按钮用的是 iOS 专用的 `UIPasteboard`
（`../IPPurity/ContentView.swift` 第 209 行），macOS 上没有这个类，
现在不许改它。**等 iOS 版上传完成后再按 `PASTEBOARD-NOTE.md` 统一合入
跨平台粘贴板方案（`#if os(macOS)` + `NSPasteboard`），合入后再编。**

同一批共享代码里另外两处 iOS-only（`ContentView.swift` 的
`.keyboardType` / `.autocapitalization`、`Components.swift` 的双参数
`onChange` 要求 macOS 14+）也记在 `PASTEBOARD-NOTE.md` 附录里，
合入时顺手一起修。下面构建命令的前提是这几处都已合入。

另外注意：仓库里共享的 iOS 代码现已是 v1.1 概率版（三个概率 + 适用场景），本 README 里写的评分圆环 / 扣分明细是按旧版 v1.0 写的；等上面 3 处合入后，macOS 版实际界面跟 iOS v1.1 一致。

## 构建（Mac 上，合入粘贴板补丁之后）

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

## 声明

- 本项目为乐何二次开发作品。
- IP 查询数据来自 ipwho.is（https://ipwho.is）与 ip-api.com（https://ip-api.com）的公开免费接口，接口权利归其各自所有，特此致谢。
- 仅供学习交流使用，禁止商业用途；使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。

（App 内页脚的同款声明在共享的 `ContentView.swift` 页脚里，等 iOS 版重传后 macOS 版自动带上，无需另改。）

## 本地验证（这台 Linux 虚拟机上已做）

- ✅ `Info.plist`、`IPPurity.entitlements`：合法 plist XML（`plistlib` 解析通过）
- ✅ `project.pbxproj`：大括号平衡；引用的 5 个 Swift 文件、`Info.plist`、
  `IPPurity.entitlements` 路径真实存在（逐个核对过）
- ✅ `make-icns.sh`：`bash -n` 语法检查通过（含 macOS 检测，未在 Linux 上执行）
- ✅ `IPPurity-macOS.xcscheme`：XML 格式正确，`BlueprintIdentifier` 与
  `project.pbxproj` 的 target ID 一致
- ✅ 未改任何现有文件（`IPPurity/` 下 Swift 文件、`Info.plist`、
  `.github/` 均未动）；未往任何仓库推东西；未索要 token/密码

## 未验证（预期内，需在 Mac / runner 上做）

- ❌ **实际编译**：本地没有 Xcode，编不过是预期内的；且上面粘贴板阻塞点未合入，
  即使有 Xcode 现在也编不过——先合入 `PASTEBOARD-NOTE.md` 的补丁再编。
- ❌ `.icns` 生成：`iconutil` 只能在 macOS 上跑，Linux 上无法生成
  `IPPurity.icns`（工程里已引用它，构建前必须先跑 `make-icns.sh`）。
- ❌ 真机运行 / Gatekeeper 放行 / 沙箱下双接口实际请求：需在 Mac 上实测。
