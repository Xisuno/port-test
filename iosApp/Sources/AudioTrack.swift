import AVFoundation

/// The beatmap's music, played with AVAudioPlayer. The engine starts it when the game clock reaches 0 and uses its
/// position to correct drift of the game clock.
final class AudioTrack {
    private let player: AVAudioPlayer

    /// Returns nil when the file is missing or cannot be decoded. The match ignores letter case, because beatmaps
    /// often name the file with different capitalization than the .osu file does.
    init?(directory: URL, filename: String) {
        guard !filename.isEmpty, let url = AudioTrack.locate(directory: directory, filename: filename),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }

        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.prepareToPlay()
        self.player = player
    }

    private static func locate(directory: URL, filename: String) -> URL? {
        let direct = directory.appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: direct.path) { return direct }

        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        guard let match = names.first(where: { $0.lowercased() == filename.lowercased() }) else { return nil }
        return directory.appendingPathComponent(match)
    }

    var isPlaying: Bool { player.isPlaying }

    /// Playback position in milliseconds.
    var positionMs: Double { player.currentTime * 1000 }

    func play() {
        player.currentTime = 0
        player.play()
    }

    func stop() {
        player.stop()
        player.currentTime = 0
    }
}
