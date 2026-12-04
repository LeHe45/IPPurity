import SwiftUI

@main
struct IPPurityApp: App {
    // 主题：默认 = 参考图那套深色毛玻璃样式，存在本地，下次打开沿用
    @StateObject private var themeManager = ThemeManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(themeManager)
                .preferredColorScheme(themeManager.preferredScheme)
        }
    }
}
