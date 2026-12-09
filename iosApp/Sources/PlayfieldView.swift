import SwiftUI

/// Loads a beatmap through the shared core and plays it.
struct PlayfieldView: View {
    let path: String
    @State private var engine: GameEngine?
    @State private var failure: String?

    var body: some View {
        Group {
            if let engine = engine {
                GameView(engine: engine)
            } else if let failure = failure {
                Text(failure).padding()
            } else {
                ProgressView("Loading beatmap...")
            }
        }
        .onAppear {
            guard engine == nil, failure == nil else { return }
            switch loadPlayfield(path: path) {
            case .failed(let message):
                failure = message
            case .loaded(let data):
                let directory = URL(fileURLWithPath: path).deletingLastPathComponent()
                let audio = AudioTrack(directory: directory, filename: data.audioFilename)
                engine = GameEngine(data: data, audio: audio)
            }
        }
        .onDisappear { engine?.stopAudio() }
        .toolbar(.hidden, for: .navigationBar)
        .background(Color.black.ignoresSafeArea())
    }
}

struct GameView: View {
    let engine: GameEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation) { timeline in
                let _ = engine.update(size: geometry.size, insets: geometry.safeAreaInsets)
                ZStack(alignment: .top) {
                    Canvas { context, size in
                        engine.draw(&context, size: size)
                    }

                    MultiTouchView(
                        onDown: { engine.touchDown(id: $0, at: $1, timestamp: $2) },
                        onMove: { engine.touchMove(id: $0, to: $1) },
                        onUp: { engine.touchUp(id: $0) },
                        onCancel: { engine.cancelTouches() }
                    )

                    hud
                    if engine.finished { results }
                }
            }
        }
    }

    private var hud: some View {
        HStack {
            Button("Close") { dismiss() }
            Button(engine.auto ? "Auto: on" : "Auto: off") { engine.auto.toggle() }
            Button("Restart") { engine.restart() }
            Button("Approach −") { engine.approachScale = max(0.8, ((engine.approachScale - 0.05) * 100).rounded() / 100) }
            Button("Approach +") { engine.approachScale = min(GameEngine.maxApproachScale, ((engine.approachScale + 0.05) * 100).rounded() / 100) }
            Text(engine.timingText).font(.system(size: 11, design: .monospaced))
            Spacer()
            Text("\(engine.combo)x  \(String(format: "%.2f", engine.accuracy * 100))%")
                .font(.system(.title3, design: .monospaced))
        }
        .buttonStyle(HUDButtonStyle())
        .padding(.horizontal)
        .padding(.top, 8)
        .foregroundColor(.white)
    }

    private var results: some View {
        VStack(spacing: 8) {
            Text("\(engine.data.artist) - \(engine.data.title) [\(engine.data.version)]").font(.headline)
            Text("300: \(engine.count300)   100: \(engine.count100)   50: \(engine.count50)   Miss: \(engine.countMiss)")
            Text("Max combo \(engine.maxCombo)   Accuracy \(String(format: "%.2f", engine.accuracy * 100))%")
            Text(engine.hasAudio
                 ? "Spinner judgement is simplified. Hit sounds come from the default skin only."
                 : "Spinner judgement is simplified. The music file was not found, so this ran silent.")
                .font(.footnote)
                .foregroundColor(.secondary)
        }
        .foregroundColor(.white)
        .padding()
        .background(Color.black.opacity(0.75))
        .cornerRadius(12)
        .frame(maxHeight: .infinity)
    }
}

/// Text buttons for the HUD with a touch target of at least 44 points, so short labels such as "Approach +" are easy
/// to hit while playing.
struct HUDButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}
