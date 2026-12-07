import SwiftUI
import UIKit
import UniformTypeIdentifiers
import ZIPFoundation
import OsuCore

@main
struct OsuDroidApp: App {
    @StateObject private var library = Library()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(library)
                .onOpenURL { library.importFiles([$0]) }
                .onAppear { library.importDroppedFiles() }
        }
    }
}

struct BeatmapEntry: Identifiable, Hashable {
    let path: String
    let title: String
    var id: String { path }
}

/// Imports `.osz` / `.osu` files into `Documents/Songs` and lists the beatmaps found there.
final class Library: ObservableObject {
    @Published var entries: [BeatmapEntry] = []
    @Published var message = "Import a beatmap package (.osz) or a single .osu file."

    private let fm = FileManager.default

    private var documents: URL { fm.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private var songs: URL { documents.appendingPathComponent("Songs", isDirectory: true) }

    init() { reload() }

    /// Imports files picked with the document picker or opened from the Files app.
    func importFiles(_ urls: [URL]) {
        var imported = 0
        var failures: [String] = []

        for url in urls {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }

            do {
                try importOne(url)
                imported += 1
            } catch {
                failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        reload()
        message = "Imported \(imported) of \(urls.count) file(s)."
            + (failures.isEmpty ? "" : "\n" + failures.joined(separator: "\n"))
    }

    /// Imports `.osz` files that were copied into the app's folder with the Files app.
    func importDroppedFiles() {
        guard let names = try? fm.contentsOfDirectory(atPath: documents.path) else { return }
        let dropped = names.filter { $0.lowercased().hasSuffix(".osz") }
            .map { documents.appendingPathComponent($0) }
            .filter { !fm.fileExists(atPath: songs.appendingPathComponent($0.deletingPathExtension().lastPathComponent).path) }

        if !dropped.isEmpty { importFiles(dropped) }
    }

    private func importOne(_ url: URL) throws {
        try fm.createDirectory(at: songs, withIntermediateDirectories: true)

        let name = url.deletingPathExtension().lastPathComponent
        let destination = songs.appendingPathComponent(name, isDirectory: true)

        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        try fm.createDirectory(at: destination, withIntermediateDirectories: true)

        switch url.pathExtension.lowercased() {
        case "osz", "zip":
            try fm.unzipItem(at: url, to: destination)
        case "osu":
            try fm.copyItem(at: url, to: destination.appendingPathComponent(url.lastPathComponent))
        default:
            throw CocoaError(.fileReadUnsupportedScheme, userInfo: [NSLocalizedDescriptionKey: "Unsupported file type"])
        }
    }

    func reload() {
        var found: [BeatmapEntry] = []

        if let enumerator = fm.enumerator(at: songs, includingPropertiesForKeys: nil) {
            for case let url as URL in enumerator where url.pathExtension.lowercased() == "osu" {
                let summary = OsuCoreInfo.shared.summarizeBeatmap(path: url.path)
                let title = summary.components(separatedBy: "\n").first ?? url.lastPathComponent
                found.append(BeatmapEntry(path: url.path, title: title))
            }
        }

        entries = found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
}

struct ContentView: View {
    @EnvironmentObject var library: Library
    @State private var showImporter = false

    private var importTypes: [UTType] {
        [UTType("com.osudroid.osz"), UTType("com.osudroid.osu"), .zip, .data].compactMap { $0 }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(library.message).font(.footnote)
                }
                Section("Beatmaps (\(library.entries.count))") {
                    ForEach(library.entries) { entry in
                        NavigationLink(entry.title) { BeatmapDetail(entry: entry) }
                    }
                }
            }
            .navigationTitle("osu!droid iOS")
            .toolbar {
                Button("Import") { showImporter = true }
            }
            .sheet(isPresented: $showImporter) {
                DocumentPicker(
                    types: importTypes,
                    onPick: { urls in
                        showImporter = false
                        library.message = "Picker returned \(urls.count) file(s), importing..."
                        library.importFiles(urls)
                    },
                    onCancel: { showImporter = false }
                )
                .ignoresSafeArea()
            }
        }
    }
}

struct BeatmapDetail: View {
    let entry: BeatmapEntry

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                NavigationLink("Play") { PlayfieldView(path: entry.path) }
                    .buttonStyle(.borderedProminent)
                Text(OsuCoreInfo.shared.summarizeBeatmap(path: entry.path))
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("Beatmap")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// UIKit document picker. With `asCopy: true` the system hands the app a copy of each chosen file inside the app's
/// sandbox, so no security scoped access to the original location (for example Downloads) is needed.
struct DocumentPicker: UIViewControllerRepresentable {
    let types: [UTType]
    let onPick: ([URL]) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: types, asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick, onCancel: onCancel) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: ([URL]) -> Void
        let onCancel: () -> Void

        init(onPick: @escaping ([URL]) -> Void, onCancel: @escaping () -> Void) {
            self.onPick = onPick
            self.onCancel = onCancel
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onPick(urls)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onCancel()
        }
    }
}
