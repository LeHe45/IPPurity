# IP 纯度 · 网页版 v2.0.0

查一个 IP 干不干净：是不是代理 / VPN、是不是机房 IP、运营商和归属地，一眼看完。
**任何设备、任何浏览器打开就能用**，不用装、不用注册、不用 Key；手机上用 Safari 打开还能添加到主屏幕，像 App 一样用。
与 iPhone 版、Windows 版、Linux 版、macOS 版同一套逻辑、同一套概率规则。

v2.0 新增：三个概率（纯度 / 机房 / 代理）+ 一句话结论 + 适用场景；网络连通性（44 站分组持续监测 + 全球延迟 13 站）；AI 风险检测（Claude / GPT 两组端点）；IP 深度查询（多源比对、DNSBL、DNS 泄露、WebRTC 出口、Cloudflare、RDAP、人机流量启发式）。做不出的项界面写「暂不支持」，不编数。
新 UI（与 iOS build-129 同步，2026-12-05）：检测页 hero 卡（地区 + 可达 X/44 大数字 + 实时/完成徽标）+ 三概率进度条 + IP 信息三列 + 风险检测两格；主题深色 / 浅色 / 跟随系统三档（默认深色参考图样式）；底部毛玻璃标签栏；进界面自动开始实时测（本机 IP 每 60 秒静默刷新 + 连通自动循环，自动检测失败不弹窗）。

## 地址

- **本机**：http://localhost:8768/（2026-12-05 实测 200）
- **公网**：隧道当前已断。日志里最后一个域名是 `2a7d5b654ab848.app.lhr.life`（2026-12-05 实测 502），v1.0 时的 `7f5417859009c5.app.lhr.life` 已失效。重跑 `bash start-tunnel.sh` 可恢复，域名会变，最新地址以 `localhost-run.log` 里最后一条为准。不要把公网地址当成永久地址发给别人长期用。

## 架构：为什么要一个服务端

页面是单文件前端（`index.html`），但查询要调多个接口，它们的限制不一样：

| 接口 | 用途 | 怎么调 |
| --- | --- | --- |
| **ipwho.is**（HTTPS，支持 CORS） | 地理位置、运营商、ASN、本机真实 IP | **浏览器直连** |
| **ipinfo.io**（HTTPS，支持 CORS） | 第三源，用于多源比对 | **浏览器直连** |
| **ip-api.com**（只支持 HTTP） | 代理 / 机房 / 移动检测 | **走服务端代理** `/api/ipapi`（失败重试一次） |
| **edns.ip-api.com**（HTTPS） | DNS 解析器出口 | **走服务端代理** `/api/edns` |
| **cloudflare.com/cdn-cgi/trace** | Cloudflare 节点与出口 | **走服务端代理** `/api/cf-trace` |
| **rdap.org** | IP 注册信息 | **走服务端代理** `/api/rdap?ip=`（校验 IP 参数） |
| **cloudflare-dns.com/dns-query**（DoH，支持 CORS） | DNSBL 黑名单、DoH 解析对照 | **浏览器直连** |
| 各平台首页 / AI 服务端点 | 连通性与 AI 风险探测 | **浏览器 no-cors 模式**（见下） |

原因：ip-api.com 免费版只支持 HTTP，手机浏览器直接调会被拦（混合内容限制）；走服务端代理就绕过去了。
所以网页版必须有一个跑着的 `server.py`，不能只把 `index.html` 单独拷走用（拷走了只能看到界面，查不到代理/机房那三项与深度查询里的代理项）。

## 文件

| 文件 | 说明 |
| --- | --- |
| `index.html` | 前端（单文件：界面 + 样式 + 全部检测逻辑） |
| `server.py` | 后端：静态文件服务 + `/api/ipapi`、`/api/edns`、`/api/cf-trace`、`/api/rdap` 四个代理（只用 Python 标准库） |
| `start-web.sh` | 启动服务（端口 8768，后台运行，掉线不回收） |
| `start-tunnel.sh` | 启动公网隧道（localhost.run，新地址写进 `localhost-run.log`） |
| `stop-web.sh` | 停服务 |
| `screenshots/` | 界面截图（v2.0 实拍）与截图实测数据 |
| `README.md` | 本文件 |

## 启动 / 停止

```bash
cd ~/workspace/ip-purity-web
bash start-web.sh      # 本机 http://localhost:8768/ 就能打开
bash start-tunnel.sh   # 再开公网隧道，地址见 localhost-run.log
bash stop-web.sh       # 停服务
```

服务用 `setsid nohup … < /dev/null &` 脱离启动，否则几分钟后会被回收（实测教训）。
如果打开是空白或连不上，先看服务还在不在：`curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8768/`，不是 200 就重跑 `start-web.sh`。

## 使用步骤

1. 打开上面的本机地址（电脑）或公网地址（手机）。
2. 打开就**自动查本机 IP**（出口 IP），不用点；同时连通 44 站自动开始持续监测，
   首页 hero 卡的 X/44 从打开起就是实时数字。自动检测失败不弹红条，
   只在 hero 下写一行“自动检测失败，正在重试…”，下次 60 秒循环再重试。
3. 想查别的 IP：在输入框填一个 IP（例如 `8.8.8.8`），点「检测该 IP」；之后每 60 秒
   静默重测这个 IP（失败保留上次结果，不弹错）。
4. 看结果：「检测」页是 hero 卡（地区 + 可达 X/44 大数字 + 实时/完成徽标，点一下进连通页）
   + 三个概率（纯度 / 机房 / 代理）+ 等级 + 一句话结论 + 适用场景（AI / 电商 / 视频 / 游戏）
   + IP 信息三列 + 风险检测两格（Claude / ChatGPT·Codex 上次结果，点一下去测）+ 8 项详情；
   旧版 100 分制评分只在下方留一行小字参考。
5. 四个 Tab 在**底部毛玻璃标签栏**：**检测 / 连通 / AI 风险 / 深度**。切到「AI 风险」
   「深度」会自动开始测；「连通」打开就已经在持续监测（见下）。
6. 主题：搜索卡下的「主题」可切深色 / 浅色 / 跟随系统，默认是深色参考图样式，
   浅色版同样精致，选了存浏览器本地、下次打开沿用。
7. 点「复制」复制当前 IP；点历史里的一条可重新检测；点「清空」清掉历史。
8. 手机想当 App 用：Safari 打开 → 点分享 → 添加到主屏幕。
9. 链接参数：`?ip=8.8.8.8` 直接查指定 IP；`?tab=connect|ai|deep` 打开即切到对应页；
   `?loop=0` 让连通性只测一轮（默认持续循环）；`?theme=dark|light|system` 只影响本次打开。

## 界面截图（v2.0 新 UI 实拍，2026-12-05）

![网页版手机尺寸：检测页新 UI，查 8.8.8.8，hero 可达 43/44，纯度 3% · 机房 95% · 代理 95% · 污染](screenshots/web-mobile.png)

![网页版桌面尺寸：连通页新 UI，查 8.8.8.8，中国组 12/12 可达](screenshots/web-desktop.png)

两张都是**真实渲染截图**（headless Chromium，手机 390×844 / 桌面 1280×900，查的是 `8.8.8.8`）。
手机图：新 UI——hero 卡（地区 + 可达大数字 + 徽标）+ 三概率进度条 + 底部毛玻璃标签栏；
纯度 3%、机房 95%、代理 95%，等级污染，旧版评分参考 10 分。
桌面图：连通页第 1 轮跑完，中国组 12/12 可达（延迟是经沙箱出口代理实测的，偏高是环境原因，数字本身是真实测到的）。

> 截图文件在 `screenshots/` 里（`web-mobile.png` / `web-desktop.png`，与本 README 同目录）。
> 因 GitHub MCP 只能推文本文件，PNG 截图需经 git / 网页端上传后才会在仓库里显示，
> 本地 `~/workspace/ip-purity-web/screenshots/` 已有最新版。

### 截图方法（重要，如实说明）

这台沙箱里的无头浏览器连不上外网（所有 HTTPS 请求都报 `ERR_TUNNEL_CONNECTION_FAILED`，连 `https://www.baidu.com/`、`https://ipwho.is/` 打开都是空；但 curl / Python 直连同一批地址是通的，v1.0 时就是这个问题）。所以截图时用了 README v1.0 里已说明的办法：

1. **拍摄前用 curl / Python 实测同一份真实数据**：`ipwho.is` / `ipinfo.io` 的 `8.8.8.8` 返回、44 站 × 3 轮 HEAD 延迟、13 站全球延迟（每站 3 轮 GET Range 取最快，超时 6 秒）、6 个 AI 端点 GET 延迟，全部实测，存进 `screenshots/data-2026-12-05.json`（可查）。
2. **由页面真实渲染出来**：截图用的就是仓库里这份 `index.html` 原样，只在 `<script>` 开头注入一段临时 fetch 桩，把浏览器发不出去的外部请求换成上一步 curl 测到的同一份数据；页面自身的概率计算、中位数、分组统计、着色、渲染逻辑一字未动。`/api/ipapi`、`/api/edns`、`/api/cf-trace`、`/api/rdap` 四路不走桩，仍由本机真实服务返回。
3. 换句话说：**界面和数据都是真的**，只是在本机沙箱里浏览器直连外网的那一步被环境挡住了；在你手机浏览器上打开是全程直连、没有这个问题的。

## 概率规则（v2.0，与 iOS 版同一套算法）

界面所有数字都从三个概率算出来，结论、类型、场景都从统一判断 `isDatacenter`（接口明确报机房，或运营商 / 机构名 / ASN 命中机房关键词表）算，不会各说各的。

| 概率 | 算法 |
| --- | --- |
| 机房概率 | ip-api 明确报机房 95；没报但运营商 / ASN 像是云厂商 / 机房段 80；否则 5 |
| 代理概率 | ip-api 报代理 95，否则 5 |
| 纯度概率 | 代理+机房 3；代理 5；机房 10；疑似机房段 45；移动 75；干净住宅 95 |

等级只按纯度概率划分：85+ 纯净，60–84 良好，30–59 一般，8–29 较差，8 以下污染。
适用场景：AI（代理不建议 / 机房概率 ≥80 慎用）；电商（代理或机房不建议，移动慎用）；视频（代理或机房慎用）；游戏（代理或机房慎用）。
旧版 100 分制（代理 -50、机房 -40、移动 -10）不再是主显示，只在结果下方留一行小字参考。

机房关键词表（与 iOS 版一字不差）：amazon、google、microsoft、azure、alibaba、aliyun、tencent、cloud、digitalocean、linode、vultr、ovh、hetzner、choopa、datacenter、data center、hosting、server、oracle、akamai、cloudflare、leaseweb、upcloud、kamatera、contabo、dedicated、colocation。

## 连通性（持续监测）

- 44 站分组：中国 12 / 日本 8 / 美国 16 / 全球 8，每站 3 轮 HEAD 取中位数，圆点逐轮点亮。
- **持续监测**：打开页面就自动开始测，测完一轮自动循环接着测，数字持续更新；点「停止监测」停下。这是 Derek 2026-12-05 明确要的（不要测一次就停）。首页 hero 卡的 X/44 与徽标（实时检测中 · 第 N 轮 / 测试完成）就是这份循环的实时数字，点 hero 进连通页。
- 分组标题实时显示「可达 X/Y · 平均 Zms · 第 N 轮」，可达数按“已有任一轮成功”实时算，与每行亮起的绿点同步。
- 全球延迟 13 站（中国 / 日本 / 新加坡 / 全球 / 美国 / 德国 / 英国 / 澳大利亚），每站 3 轮 GET 直测取最快、超时 6 秒（与 iOS build-129 一致：不走 HEAD，个别站会把 HEAD 挂起拖慢），副标题如实写“HTTP 请求耗时（含 DNS 与建连）”，每轮跟着重测 1 次。浏览器限制：no-cors 下 Range 不是 CORS 安全头、会被丢弃，实际发的是普通 GET，不读正文。
- 延迟着色：≤150ms 绿，151–350ms 琥珀，>350ms 红。

## AI 风险检测

- 两组端点逐个 GET 实测：Claude（claude.ai、anthropic.com）；GPT（ChatGPT、OpenAI API、Codex、GitHub Copilot）。
- 本机评估分 = 纯度概率（≥70 低风险、≥50 中风险、否则高风险）；服务端点全不通则无法评估。
- 分数是本机评估分，不是 Claude / OpenAI 的官方分数。

## IP 深度查询

| 项 | 做法 |
| --- | --- |
| 多源比对 | ipwho.is / ip-api.com / ipinfo.io 三源并排（国家、地区、城市、ASN、运营商、经纬度），不一致标黄；结论仍以「检测」页统一判断为准 |
| 滥用与黑名单 | Cloudflare DoH 查 4 个 DNSBL（Spamhaus ZEN、SpamCop、Abuseat CBL、DroneBL），有答案=已收录 |
| DNS 泄露 | `/api/edns` 拿解析器出口 IP 与归属；DoH 解析 example.com 作对照；解析器地区与出口地区一致=未见泄露 |
| WebRTC UDP 出口 | 浏览器原生 RTCPeerConnection + STUN（stun.l.google.com:19302、stun.cloudflare.com:3478），读 srflx candidate 的出口 IP 与 TCP 出口比对 |
| Cloudflare | `/api/cf-trace`：CF 看到的出口 IP、命中节点（城市对照表）、节点地区、WARP、协议、延迟；与本机出口不一致会提示分流 |
| 注册信息 RDAP | `/api/rdap?ip=`：网段、注册机构、注册国家、滥用联系 |
| 人机流量 | 启发式：代理/机房出口=机器流量特征，移动=混合，住宅=人类流量特征（界面写明是启发式） |
| 端口探测 | **暂不支持**：浏览器无法发起 TCP 连接（18 个常用端口列表只作展示） |
| VPN / 代理配置 | **暂不支持**：浏览器读不到本机接口与系统代理设置 |

## 浏览器限制（页面里已写明，不编数据）

- **跨域**：浏览器 fetch 到第三方站会被 CORS 拦。连通性与 AI 风险用 fetch no-cors 模式（opaque 响应：能测通断与延迟，读不到状态码和正文）——所以只分「可达 / 超时 / 失败」，「被拦截 / 受限」这一档浏览器测不出来；AI 风险的拦截页特征词检测做不了，分数仍按纯度概率算，「被拦截封顶 25 分」那条在浏览器里不适用，页面里写明了。
- **TCP 端口探测、系统 VPN/代理配置检测**：浏览器做不了，写「暂不支持」。
- **DNSBL**：走 Cloudflare DoH JSON 接口直连。
- **DNS 泄露**：EDNS 解析器走服务端 `/api/edns` 代理；系统解析读不到，对照改用 DoH 解析 example.com。
- **WebRTC/STUN**：浏览器原生 RTCPeerConnection，不手写 UDP。
- **Cloudflare trace、RDAP**：走服务端代理；RDAP 校验 IP 参数。
- **ipinfo.io**：浏览器直接 fetch（支持 CORS）。

## 数据来源（免费、无需 Key）

- **ipwho.is**（HTTPS）：地理位置、运营商、ASN
- **ip-api.com**（HTTP，经服务端代理）：代理 / 机房 / 移动检测、EDNS 解析器出口
- **ipinfo.io**（HTTPS）：第三源，多源比对
- **cloudflare-dns.com**（DoH）：DNSBL 与 DNS 对照解析
- **cloudflare.com/cdn-cgi/trace、rdap.org**（经服务端代理）：Cloudflare 检测、注册信息

ip-api.com 免费版限流 45 次/分钟，别连续狂点。

## 历史记录

存在浏览器本地（`localStorage`，键 `ippurity.history.v1`，与 v1.0 同一个键），最多 20 条，只存在你自己的浏览器里，不上传。v2.0 起存的是纯度概率（旧条目存的是 100 分制分数，显示时兼容）。

## 注意事项

- 隧道是 localhost.run **免费版**：会限速、会断线，断了重跑 `start-tunnel.sh` 即可，域名会变。
- 服务只在**这台虚拟机开着的时候**可用；虚拟机关了，公网地址也打不开。
- 不要在页面里输入密码、身份证号这类东西——这个页面只需要一个 IP 地址。

## 声明

- 本项目为乐何二次开发作品。
- 仅供学习交流使用，禁止商业用途。
- 使用须符合中国大陆内地相应的法律法规，禁止从事违法行为。
