import SwiftUI

@main
struct DjuuMusicApp: App {
    @State private var player = PlayerModel.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LocalStore.syncAuthCookie()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .preferredColorScheme(.dark)
                .tint(.accentColor)
                .task { await DjuuAPI.keepAlive() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task { await DjuuAPI.keepAlive() }
                    }
                }
        }
    }
}
