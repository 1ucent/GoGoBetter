import SwiftUI
import UIKit

@main
struct GogoConnectApp: App {
    init() {
        // Let the wallpaper show behind the tab bar (no black chin).
        let appearance = UITabBarAppearance()
        appearance.configureWithTransparentBackground()
        UITabBar.appearance().standardAppearance = appearance
        UITabBar.appearance().scrollEdgeAppearance = appearance
        UITabBar.appearance().isTranslucent = true
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}
