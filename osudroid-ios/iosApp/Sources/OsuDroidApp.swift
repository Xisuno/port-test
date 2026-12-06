import SwiftUI
import OsuCore

@main
struct OsuDroidApp: App {
    var body: some Scene {
        WindowGroup {
            VStack(spacing: 12) {
                Text("osu!droid iOS").font(.title)
                Text(OsuCoreInfo.shared.describe())
                    .font(.footnote)
                    .multilineTextAlignment(.center)
            }
            .padding()
        }
    }
}
