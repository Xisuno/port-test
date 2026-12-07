import SwiftUI

/// Loads a beatmap through the shared core and plays it.
struct PlayfieldView: View {
    let path: String
    @State private var result: PlayfieldLoadResult?

    var body: some View {
        Group {
            switch result {
            case .none:
                ProgressView("Loading beatmap...")
            case .some(.failed(let message)):
                Text(message).padding()
            case .some(.loaded(let data)):
                GameView(engine: GameEngine(data: data))
            }
        }
        .onAppear {
            if result == nil { result = loadPlayfield(path: path) }
        }
        .toolbar(.hidden, for: .navigationBar)
        .background(Color.black.ignoresSafeArea())
    }
}

struct GameView: View {
    let engine: GameEngine
    @Environment(\.dismiss) private var dismiss
    @State private var dragging = false

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation) { timeline in
                let _ = engine.update(now: timeline.date, size: geometry.size)
                ZStack(alignment: .top) {
                    Canvas { context, size in
                        engine.draw(&context, size: size)
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if !dragging {
                                    dragging = true
                                    engine.touchDown(at: value.startLocation)
                                }
                                engine.touchMove(to: value.location)
                            }
                            .onEnded { _ in
                                dragging = false
                                engine.touchUp()
                            }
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
            Spacer()
            Text("\(engine.combo)x  \(String(format: "%.2f", engine.accuracy * 100))%")
                .font(.system(.title3, design: .monospaced))
        }
        .padding(.horizontal)
        .padding(.top, 8)
        .foregroundColor(.white)
    }

    private var results: some View {
        VStack(spacing: 8) {
            Text("\(engine.data.artist) - \(engine.data.title) [\(engine.data.version)]").font(.headline)
            Text("300: \(engine.count300)   100: \(engine.count100)   50: \(engine.count50)   Miss: \(engine.countMiss)")
            Text("Max combo \(engine.maxCombo)   Accuracy \(String(format: "%.2f", engine.accuracy * 100))%")
            Text("Slider and spinner judgement is simplified and there is no audio yet.")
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
