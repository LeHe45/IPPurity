# IP 纯度 · iPhone App

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。

## 声明

- 本项目为乐何原创。
- 仅供学习交流使用，禁止商业用途。
- 使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。

## 功能

- **本机 IP 一键检测**：打开 App 自动查当前网络的出口 IP
- **任意 IP 查询**：输入 IPv4 / IPv6 地址查纯度
- **纯度评分 0–100**：大圆环动画展示，等级分五档——纯净 / 良好 / 一般 / 较差 / 污染
- **扣分明细**：代理 -50、机房 -40、移动网络 -10，每一项都列出来
- **详情卡片**：位置、运营商、ASN、IP 类型、代理/VPN、机房、时区、经纬度
- **检测历史**：最近 20 条自动保存，点一下重新检测
- **一键复制 IP**

## 设计

深色主题 + 磨砂玻璃卡片 + 彩色评分圆环，图标是发光盾牌 + 雷达波。

## 纯度评分规则

100 分起扣：

| 特征 | 扣分 |
| --- | --- |
| 代理 / VPN / Tor 出口 | -50 |
| 机房 / 数据中心 IP | -40 |
| 移动蜂窝网络 | -10 |

等级：90+ 纯净，70–89 良好，50–69 一般，30–49 较差，30 以下污染。

## 数据来源（免费、无需 Key）

- **ipwho.is**（HTTPS）：地理位置、运营商、ASN
- **ip-api.com**（HTTP）：代理 / 机房 / 移动检测

两个接口并行查询，互相补全。ip-api.com 免费版只支持 HTTP，已在 `Info.plist` 里配好 ATS 例外（只放行 `ip-api.com` 这一个域名）。

注意：ip-api.com 免费版限流 45 次/分钟，别连续狂点。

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
  Info.plist
.github/workflows/ios.yml   GitHub Actions 自动打包（无 Mac 也能出包）
```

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
2. 点 Actions → 选 `Build unsigned IPA` → Run workflow
3. 跑完后在 Artifacts 里下载 `IPPurity-unsigned`，里面就是未签名的 `.ipa`
4. 用你自己的签名工具签名安装（ESign、AltStore、Scarlet、GBox、爱思助手都可以）

### 方法 C：Mac 命令行

```bash
xcodebuild -project IPPurity.xcodeproj -scheme IPPurity \
  -configuration Release -destination 'generic/platform=iOS' \
  -archivePath build/IPPurity.xcarchive archive
```

再把 `.xcarchive/Products/Applications/IPPurity.app` 装进 `Payload/` 文件夹打成 zip 改后缀 `.ipa`，签名后安装。

## 要求

- iOS 17.0+
- Xcode 16+
- 纯 SwiftUI，无第三方依赖
