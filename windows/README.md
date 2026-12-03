# IP 纯度 · Windows 版

> **你在 Windows 上用就跑这个。**其他系统：iPhone App → [IPPurity/](../IPPurity/)；浏览器 → [web/](../web/)；macOS → [macos/](../macos/)；Linux → [linux/](../linux/)。

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
与网页版同一套逻辑、同一套评分规则（v1.0 的 100 分起扣；iOS 版现已是 v1.1 概率版）。

## 功能

- **本机 IP 一键检测**：打开自动查当前网络的出口 IP
- **任意 IP 查询**：输入 IPv4 / IPv6 地址查纯度
- **纯度评分 0–100**：自绘圆环动画展示，等级分五档——纯净 / 良好 / 一般 / 较差 / 污染
- **扣分明细**：代理 -50、机房 -40、移动网络 -10，每一项都列出来
- **详情卡片**：位置、运营商、ASN、IP 类型、代理/VPN、机房、时区、经纬度
- **检测历史**：最近 20 条自动保存到 `%APPDATA%\IPPurity\history.json`，点一下重新检测
- **一键复制 IP**

## 使用步骤

1. 双击 `IPPurity.exe` 打开（首次运行 SmartScreen 拦就点“更多信息 → 仍要运行”，见下安装一节）。
2. 打开就**自动查本机 IP**（出口 IP），不用点。
3. 想查别的 IP：在输入框填一个 IP（例如 `8.8.8.8`），点「检测该 IP」，或按回车。
4. 看结果：大圆环是纯度评分（0–100），下面有等级、建议、扣分明细、8 项详情。
5. 点「复制」复制当前 IP；点历史里的一条可重新检测。

## 界面截图

![Windows 版界面：查 8.8.8.8，10 分·污染](../screenshots-new/windows-preview.png)

上图是**设计预览图**（按 `MainForm.cs` / `ScoreRingControl.cs` 的真实代码忠实渲染：600×920 单窗口、深色主题、
自绘评分环、2 列×4 行详情卡片），不是真机实拍——本机是 Linux，没有 Windows 也没有 .NET，不能实跑截图。
图中数据是 2026-12-03 实测的 `8.8.8.8` 真实结果（10 分·污染：代理 -50、机房 -40），与网页版实拍、Linux 实测一致。

## 设计

深色主题：窗口背景近黑深蓝 `#05070F`、卡片面板 `#121829`、青→蓝渐变主按钮。
等级颜色：纯净 `#33D98C`、良好 `#4DCCDA`、一般 `#FFBF40`、较差 `#FF8C33`、污染 `#FF4D59`。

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

两个接口并行查询，互相补全。**注意：ip-api.com 免费版只支持 HTTP，HTTPS 会失败**，
所以代码里固定用 `http://ip-api.com/json/...`，不要改成 HTTPS。
ip-api.com 免费版限流 45 次/分钟，别连续狂点。

## 目录结构

```
windows/
  IPPurity.csproj       .NET 8 WinForms 工程（net8.0-windows、UseWindowsForms、WinExe）
  Program.cs            入口（STAThread，跑 MainForm）
  MainForm.cs           单窗口主界面（代码搭建界面，无设计器 .resx）+ 渐变按钮
  Models.cs             IPReport、PurityLevel、评分函数（100 起扣）
  ApiService.cs         HttpClient 并行调 ipwho.is + ip-api.com
  HistoryStore.cs       历史存 JSON 到 %APPDATA%/IPPurity/history.json，最多 20 条
  ScoreRingControl.cs   自绘圆弧评分环（刻度盘 + 进度弧 + 中央分数/等级）
  README.md             本文件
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

- 本项目为乐何二次开发作品。
- IP 查询数据来自 ipwho.is（https://ipwho.is）与 ip-api.com（https://ip-api.com）的公开免费接口，接口权利归其各自所有，特此致谢。
- 仅供学习交流使用，禁止商业用途；使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。
