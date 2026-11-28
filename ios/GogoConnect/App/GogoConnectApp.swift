import SwiftUI

@main
struct GogoConnectApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .tint(Tokens.Colors.accent)
        }
    }
}
