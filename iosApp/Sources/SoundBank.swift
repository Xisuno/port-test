import AVFoundation

/// The default skin's hit sounds (`normal-hitnormal`, `soft-slidertick`, ...). Every sample is decoded once into memory
/// and played through an AVAudioEngine with a pool of player nodes, which starts a sound without the stall that
/// AVAudioPlayer.play() causes on the main thread. Nodes are used round-robin; a new sound interrupts the oldest one
/// only when all nodes are busy.
final class SoundBank {
    private let engine = AVAudioEngine()
    private var nodes: [AVAudioPlayerNode] = []
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private var missing = Set<String>()
    private var format: AVAudioFormat?
    private var nextNode = 0

    private static let nodeCount = 16
    private static let volume: Float = 0.8

    /// Decodes the given samples and starts the audio engine. Names without a bundled file are remembered as missing
    /// and skipped when played.
    func preload(_ names: Set<String>) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setPreferredIOBufferDuration(0.005)
        try? session.setActive(true)

        for name in names { _ = buffer(for: name) }
        guard format == nil, let first = buffers.values.first else { return }

        format = first.format
        for _ in 0..<SoundBank.nodeCount {
            let node = AVAudioPlayerNode()
            node.volume = SoundBank.volume
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: first.format)
            nodes.append(node)
        }
        startEngine()
    }

    func play(_ names: [String]) {
        guard !nodes.isEmpty else { return }
        if !engine.isRunning { startEngine() }

        for name in names {
            guard let buffer = buffers[name], buffer.format == format else { continue }

            let node = nodes[nextNode]
            nextNode = (nextNode + 1) % nodes.count
            node.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        }
    }

    private func startEngine() {
        engine.prepare()
        guard (try? engine.start()) != nil else { return }
        for node in nodes { node.play() }
    }

    private func buffer(for name: String) -> AVAudioPCMBuffer? {
        if let existing = buffers[name] { return existing }
        if missing.contains(name) { return nil }

        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
              let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else {
            missing.insert(name)
            return nil
        }

        buffers[name] = buffer
        return buffer
    }
}
