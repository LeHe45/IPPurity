# IP纯度查询 · 多平台

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
iOS 版 v1.1 起直接给出三个概率——纯度概率、机房概率、代理概率（估算值，依据检测信号综合判断）；
五档：纯净、良好、一般、较差、污染；另有适用场景（AI / 电商 / 视频 / 游戏）和中英文切换。
数据来源：双接口并行（ipwho.is 查地理/运营商/ASN；ip-api.com 查代理/机房/移动）。
各设备详细参考资料见 [DEVICE-REFERENCE.md](DEVICE-REFERENCE.md)。

## 声明

- 本项目为乐何原创。
- 仅供学习交流使用，禁止商业用途。
- 使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。

## 版本总览

| 版本 | 文件夹 | 状态（2026-12-03） | 一句话说明 |
| --- | --- | --- | --- |
| **iOS（iPhone App）** | **根目录（本目录）** | 代码完成；GitHub Actions 出包流程已通，见下「构建状态」 | SwiftUI，iOS 17+，未签名 .ipa 需自己签名安装 |
| **网页版** | `~/workspace/ip-purity-web/` | 已上线可用（本机 + 公网隧道） | 任何浏览器打开即用，手机可添加到主屏幕 |
| **Windows** | `windows/` | 工程完成，**未实编**（本机无 Windows / .NET） | .NET 8 WinForms，单文件 exe，打开即用 |
| **Linux** | `linux/` | 完成，**已实测** | Python 标准库 CLI，可打单文件可执行程序 |
| **macOS** | `macos/` | 骨架完成，**未实编**（3 处 iOS-only 代码待合入，本机无 Xcode） | 与 iOS 共享同一份 Swift 源码 |
| Android | — | **已取消** | 2026-12-03 决定取消（本机编不出 APK），不再提供 |

## 为什么 iOS 在根目录、网页版在外面

- **iOS 在根目录，是故意的**：GitHub 仓库与 Actions 工作流（`.github/workflows/ios.yml`）都指向仓库根目录
  （`IPPurity.xcodeproj`、`IPPurity/`、`tools/` 都在根目录）。把 iOS 移进子文件夹会弄断工作流的路径，
  所以 iOS 版就是根目录本身，**不要移动它**。本 README 的后半部分就是 iOS 版的详细说明。
- **网页版在 `~/workspace/ip-purity-web/`，也是故意的**：它是一个独立跑着的服务（`server.py` + `index.html`，
  端口 8768 + 公网隧道），跟 Xcode 工程不是一回事；放外面是为了一眼分清「工程」和「服务」。
  它的详细说明在它自己的 `README.md` 里。

## 共同逻辑

### 纯度评分规则

100 分起扣：

| 特征 | 扣分 |
| --- | --- |
| 代理 / VPN / Tor 出口 | -50 |
| 机房 / 数据中心 IP | -40 |
| 移动蜂窝网络 | -10 |

等级：90+ 纯净，70–89 良好，50–69 一般，30–49 较差，30 以下污染。

### 数据来源（免费、无需 Key）

- **ipwho.is**（HTTPS）：地理位置、运营商、ASN
- **ip-api.com**（HTTP）：代理 / 机房 / 移动检测

两个接口并行查询，互相补全。ip-api.com 免费版只支持 HTTP（HTTPS 会失败）、限流 45 次/分钟，别连续狂点。

### 各版本入口

- iOS：本文件后半部分
- 网页版：[`~/workspace/ip-purity-web/README.md`](../ip-purity-web/README.md)
- Windows：[`windows/README.md`](windows/README.md)
- Linux：[`linux/README.md`](linux/README.md)
- macOS：[`macos/README.md`](macos/README.md)

---

# iOS 版 · iPhone App（本目录）

## 功能

- **本机 IP 一键检测**：打开 App 自动查当前网络的出口 IP
- **任意 IP 查询**：输入 IPv4 / IPv6 地址查纯度
- **纯度评分 0–100**：大圆环动画展示，等级分五档——纯净 / 良好 / 一般 / 较差 / 污染
- **扣分明细**：代理 -50、机房 -40、移动网络 -10，每一项都列出来
- **详情卡片**：位置、运营商、ASN、IP 类型、代理/VPN、机房、时区、经纬度
- **检测历史**：最近 20 条自动保存，点一下重新检测
- **一键复制 IP**

## 界面截图

![iOS 版界面：查 8.8.8.8，10 分·污染](screenshots/ios-preview.png)

上图是**设计预览图**（按 `ContentView.swift` / `Components.swift` 的真实代码忠实渲染：深色磨砂玻璃、四色光晕、
评分圆环带刻度盘、卡片式扣分与详情），不是真机实拍——本机是 Linux 虚拟机，没有 Xcode 也没有 iPhone 模拟器。
图中数据是 2026-12-03 实测的 `8.8.8.8` 真实结果（10 分·污染：代理 -50、机房 -40），与网页版实拍、Linux 实测一致。

## 设计

深色主题 + 磨砂玻璃卡片 + 彩色评分圆环，图标是发光盾牌 + 雷达波。
背景四色光晕缓慢漂移；评分圆环带刻度盘、辉光、数字滚动；等级下有五档刻度；建议和扣分做成卡片、扣分带 pill；
详情卡片带图标底座、警示 tint；输入框聚焦亮边；按钮和卡片带投影描边。

## 数据来源

- **ipwho.is**（HTTPS）：地理位置、运营商、ASN
- **ip-api.com**（HTTP）：代理 / 机房 / 移动检测

ip-api.com 免费版只支持 HTTP，已在 `Info.plist` 里配好 ATS 例外（只放行 `ip-api.com` 这一个域名）。

## 目录结构

```
IPPurity.xcodeproj/          Xcode 工程
IPPurity/
  IPPurityApp.swift          入口
  ContentView.swift          主界面
  IPModels.swift             数据模型 + 评分规则
  IPService.swift            双接口查询 + 历史记录
  Components.swift           评分圆环 / 卡片 / 按钮样式
  Assets.xcassets/           图标 + 主题色
  Info.plist                 （含 CFBundleIdentifier，见构建状态）
.github/workflows/ios.yml   GitHub Actions 自动打包（无 Mac 也能出包）
tools/                       图标 base64 分片（工作流里拼回 AppIcon）
screenshots/                 界面截图（设计预览图）
```

## 环境要求

- iOS 17.0+
- Xcode 16+（只在有 Mac 时需要）
- 纯 SwiftUI，无第三方依赖
- Bundle ID：`com.ippurity.app`（Team 为空，需填你自己的；和别人撞了就改成你自己的，例如 `com.你的名字.ippurity`）

## 构建状态（2026-12-03）

- 工作流 `.github/workflows/ios.yml` 已在仓库里：push 到 main 自动触发，跑完在 Release 里发未签名的 `.ipa`，Artifacts 里也有。
- 前两次构建失败：Archive 步骤报缺少 Bundle Identifier。查明是 `Info.plist` 里根本没有 `CFBundleIdentifier` 这一项，
  而工程用的是文件版 `Info.plist`（`GENERATE_INFOPLIST_FILE=NO`），Xcode 不会自己补。已补上
  `<key>CFBundleIdentifier</key><string>$(PRODUCT_BUNDLE_IDENTIFIER)</string>`（提交 `a05e4f9`），构建 #3 已触发。
- **以 Actions 页最新结果为准**：https://github.com/LeHe45/IPPurity/actions ——看到绿色的对勾、Release 里出现
  `IPPurity-unsigned.ipa` 才算编出来了。

## 做出 .ipa 的方法

### 方法 A：有 Mac + Xcode（最稳）

1. 用 Xcode 打开 `IPPurity.xcodeproj`
2. 左侧选 IPPurity target → Signing & Capabilities → Team 选你自己的开发者账号
3. Bundle Identifier 默认是 `com.ippurity.app`，和别人撞了就改成你自己的（比如 `com.你的名字.ippurity`）
4. 顶部设备选「Any iOS Device」，菜单 Product → Archive
5. Archive 完成后点 Distribute App → Ad Hoc 或 Development → 导出得到 `.ipa`
6. 用爱思助手、ESign、AltStore 等装到手机上

个人免费 Apple ID 也能签：有效期 7 天，到期重新签一次再装。

### 方法 B：没有 Mac（GitHub Actions 自动打包）

1. 在 GitHub 新建一个仓库，把这个项目整个传上去
2. push 到 main 就自动触发 `Build unsigned IPA`（或点 Actions → 选它 → Run workflow 手动触发）
3. 跑完后在 Releases 里下载 `IPPurity-unsigned.ipa`（Artifacts 里也有同名文件）
4. 用你自己的签名工具签名安装（ESign、AltStore、Scarlet、GBox、爱思助手都可以）

**注意：编出来的是未签名的 `.ipa`，必须签名才能装到手机上。**

### 方法 C：Mac 命令行

```bash
xcodebuild -project IPPurity.xcodeproj -scheme IPPurity \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/IPPurity.xcarchive archive
```

再把 `.xcarchive/Products/Applications/IPPurity.app` 装进 `Payload/` 文件夹打成 zip 改后缀 `.ipa`，签名后安装。
