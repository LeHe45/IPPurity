# 粘贴板跨平台方案（合入说明）

> 状态：**已合入（2026-12-05）。**
> iOS v2.0 构建通过（run #70，提交 `14b04710`）后，本文的补丁与附录的两处、
> 外加 AI Tab 图标一处，共 4 处改动已全部合入共享源码；macOS 工程也已登记
> 9 个新文件并升到 2.0。**实际编译仍未验证**（本机无 Xcode，工作流里也无
> macOS 构建任务，需走网页端加任务后在 CI 上实编验证）。

## 1. 阻塞点（主因）

`ContentView.swift` → `resultView(_:)` 里的复制按钮：

```swift
Button {
    UIPasteboard.general.string = report.ip   // ← iOS 专用，macOS 上没有 UIPasteboard
    copied = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
} label: {
    Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
    ...
}
```

`UIPasteboard` 是 UIKit（iOS）才有的类，macOS target 编译到这一行会报错，
整个 macOS 版编不过。**不要假装它能编过。**

## 2. 合入方案（已合入 2026-12-05，两处改动，都在 `ContentView.swift`）

### 改动 A：文件顶部加条件导入

```swift
import SwiftUI
#if os(macOS)
import AppKit
#endif
```

### 改动 B：复制按钮那一处改成跨平台分支

```swift
Button {
    #if os(macOS)
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(report.ip, forType: .string)
    #else
    UIPasteboard.general.string = report.ip
    #endif
    copied = true
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
} label: {
    ...
}
```

要点：

- macOS 分支用 `NSPasteboard.general.clearContents()` + `setString(_:forType: .string)`，
  先清空再写入是标准做法（否则旧内容可能残留多项）。
- iOS 分支原样保留 `UIPasteboard.general.string`，iOS 行为不变。
- 只改 `ContentView.swift` 这一处；`IPModels.swift` / `IPService.swift` /
  `Components.swift` / `IPPurityApp.swift` 里没有粘贴板调用，不用动。

## 3. 合入后验证

```bash
cd macos
./make-icns.sh   # 先在 Mac 上生成 IPPurity.icns（见 README）
xcodebuild -project IPPurity-macOS.xcodeproj -scheme IPPurity-macOS \
  -configuration Release build CODE_SIGN_IDENTITY="-"
```

编过之后再点一次结果页的「复制」按钮，粘贴到别处确认 IP 能贴出来。

---

## 附录：同一批共享代码里另外两处 iOS-only（合入时顺手一起修）

合入粘贴板补丁时，这两处不修的话 macOS 依然编不过，2026-12-05 已一并合入
（方案 1 落地：macOS 用单参数版，iOS 保留双参数版）。

### A. `ContentView.swift` 第 137–138 行：输入框的 iOS 修饰符

```swift
TextField("输入 IP 地址，例如 8.8.8.8", text: $inputIP, onEditingChanged: { isEditing = $0 })
    .keyboardType(.numbersAndPunctuation)   // ← iOS 才有，macOS 没有
    .autocapitalization(.none)              // ← iOS 才有，macOS 没有
    .disableAutocorrection(true)
```

修复（只包住 iOS 才有的两行，`disableAutocorrection` macOS 上有，保留）：

```swift
TextField("输入 IP 地址，例如 8.8.8.8", text: $inputIP, onEditingChanged: { isEditing = $0 })
    #if os(iOS)
    .keyboardType(.numbersAndPunctuation)
    .autocapitalization(.none)
    #endif
    .disableAutocorrection(true)
```

macOS 的 TextField 本来就没有软键盘类型和自动大写，包起来后行为不变。

### B. `Components.swift`：两参数 `onChange` 要求 macOS 14+

```swift
.onChange(of: score) { _, newValue in   // ← 双参数形式只在 macOS 14+ / iOS 17+ 可用
```

本工程最低支持 macOS 13.0，直接编会报 availability 错误。修复（二选一）：

```swift
// 方案 1（推荐）：改回 macOS 13 就有的单参数形式
.onChange(of: score) { newValue in
    withAnimation(.easeOut(duration: 1.0)) {
        progress = CGFloat(newValue) / 100
        animatedScore = CGFloat(newValue)
    }
}
```

```swift
// 方案 2：保留双参数，包一层版本判断（改动更大，不推荐）
if #available(macOS 14.0, *) {
    ...
}
```

`onAppear` 里的初始动画不受影响，不用动。

### C. `ContentView.swift`：AI Tab 图标 `brain.head.profile` 在 macOS 13 上没有

`brain.head.profile` 是 SF Symbols 5 的符号（macOS 14+），本工程最低支持
macOS 13.0，用它在 macOS 13 上会显示为空白图标。2026-12-05 已合入：

```swift
Label("tab.ai".localized(lang), systemImage:
    #if os(macOS)
    "brain"   // SF Symbols 2 就有，macOS 11+ 可用
    #else
    "brain.head.profile"
    #endif
)
```

其余符号（`shield.lefthalf.filled`、`network`、`doc.text.magnifyingglass`、
`arrow.clockwise`、`location.fill` 等）macOS 13 上都有，不用改。
