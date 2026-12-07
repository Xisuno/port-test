import SwiftUI
import UniformTypeIdentifiers
import OsuCore

@main
struct OsuDroidApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @State private var showImporter = false
    @State private var summary = OsuCoreInfo.shared.describe()

    var body: some View {
        VStack(spacing: 16) {
            Text("osu!droid iOS").font(.title)
            Text(summary)
                .font(.footnote)
                .multilineTextAlignment(.center)
            Button("Open .osu file") { showImporter = true }
        }
        .padding()
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data]) { result in
            switch result {
            case .success(let url):
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                summary = OsuCoreInfo.shared.summarizeBeatmap(path: url.path)
            case .failure(let error):
                summary = "Could not open file: \(error.localizedDescription)"
            }
        }
    }
}
