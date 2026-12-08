import AVFoundation

/// The default skin's hit sounds (`normal-hitnormal`, `soft-slidertick`, ...), played with AVAudioPlayer. Every sample
/// has a small pool of players so that fast streams can overlap the same sound.
final class SoundBank {
    private var pools: [String: [AVAudioPlayer]] = [:]
    private var nextPlayer: [String: Int] = [:]
    private static let poolSize = 6
    private static let volume: Float = 0.8

    /// Loads the given samples ahead of time so the first hit does not stall on file decoding. Names without a
    /// bundled file are remembered as missing and silently skipped when played.
    func preload(_ names: Set<String>) {
        for name in names { _ = pool(for: name) }
    }

    func play(_ names: [String]) {
        for name in names {
            guard let pool = pool(for: name) else { continue }

            let index = nextPlayer[name, default: 0]
            nextPlayer[name] = (index + 1) % pool.count

            let player = pool[index]
            if player.isPlaying { player.currentTime = 0 }
            player.play()
        }
    }

    private func pool(for name: String) -> [AVAudioPlayer]? {
        if let existing = pools[name] { return existing.isEmpty ? nil : existing }

        var players: [AVAudioPlayer] = []
        if let url = Bundle.main.url(forResource: name, withExtension: "wav") {
            for _ in 0..<SoundBank.poolSize {
                guard let player = try? AVAudioPlayer(contentsOf: url) else { break }
                player.volume = SoundBank.volume
                player.prepareToPlay()
                players.append(player)
            }
        }

        pools[name] = players
        return players.isEmpty ? nil : players
    }
}
