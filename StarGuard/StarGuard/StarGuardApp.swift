import SwiftUI

@main
struct StarGuardApp: App {
    @StateObject private var progress = ProgressStore()
    @StateObject private var audio = AudioManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(progress)
                .environmentObject(audio)
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
        }
    }
}
