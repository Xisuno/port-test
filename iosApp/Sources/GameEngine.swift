import SwiftUI

/// Plays a beatmap on a SwiftUI Canvas without audio. Judgement of sliders and spinners is simplified and does not
/// use the core's nested hit objects or its score formula yet.
final class GameEngine {
    let data: PlayfieldData
    private(set) var objects: [RuntimeObject]

    var auto = false
    private(set) var time: Double
    private(set) var finished = false
    private(set) var combo = 0
    /// Offset in ms of the last press that landed on an object; negative is early.
    private(set) var lastOffset: Double?

    /// Frames per second, averaged over the last frames (shown on the HUD to tell stutter from a timing problem).
    /// How long objects are visible before their hit time, as a multiplier of the beatmap's preempt. It changes only
    /// what is drawn and when objects appear, never the hit windows, and is remembered between launches.
    ///
    /// The default 1.15 is measured, not derived: on a map with AR 9.8 (479 ms by the formula) it matched the approach
    /// speed of osu!droid without mods (1.15), and 1.05 matched osu!droid with Hard Rock. The cause in osu!droid's
    /// code is unknown; see the HANDOFF notes before relying on it for other approach rates.
    static let defaultApproachScale = 1.15

    var approachScale: Double = {
        let stored = UserDefaults.standard.double(forKey: "approachScale")
        return stored > 0 ? stored : GameEngine.defaultApproachScale
    }() {
        didSet { UserDefaults.standard.set(approachScale, forKey: "approachScale") }
    }
    static let maxApproachScale = 1.6

    /// Fraction of the exact osu!droid size that circles and slider bodies are drawn at. Hit areas keep the exact size.
    private static let drawScale: CGFloat = 0.92

    private func preempt(_ d: PlayfieldObject) -> Double { d.preempt * approachScale }

    private(set) var fps = 0.0
    private var lastFrameUptime: Double?

    var timingText: String {
        let preempt = data.objects.first?.preempt ?? 0
        var text = String(format: "AR %.1f (%.0f ms x%.2f)  ±%.0f/%.0f/%.0f ms  %.0f fps",
                          data.ar, preempt, approachScale, data.greatWindow, data.okWindow, data.mehWindow, fps)
        if let lastOffset { text += String(format: "  last %+.0f", lastOffset) }
        return text
    }
    private(set) var maxCombo = 0
    private(set) var count300 = 0
    private(set) var count100 = 0
    private(set) var count50 = 0
    private(set) var countMiss = 0

    private let baseTime: Double
    private let audio: AudioTrack?
    private var audioStarted = false
    /// The game clock is only corrected when it differs from the music by more than this, in milliseconds.
    private static let audioResyncMs = 60.0
    private let lastEndTime: Double
    /// System uptime at which gameplay time was `baseTime`. UITouch timestamps use the same clock.
    private var startUptime: TimeInterval?
    private var cursor = 0
    /// One cursor per finger on the screen, keyed by the touch slot reported by the touch view. Like osu!droid, every
    /// finger keeps its own position; no finger replaces another.
    private final class TouchCursor {
        var position: CGPoint
        var lastAngle: Double?
        let pressOrder: Int

        init(position: CGPoint, pressOrder: Int) {
            self.position = position
            self.pressOrder = pressOrder
        }
    }

    private var cursors: [Int: TouchCursor] = [:]
    private var pressCount = 0
    private static let maxCursors = 10
    private var scale: CGFloat = 1
    private var origin = CGPoint.zero

    private static let fieldWidth: CGFloat = 512
    private static let fieldHeight: CGFloat = 384
    /// osu!droid draws the 512x384 field at 80% of the screen height, which leaves (480 - 384) / 2 osu!pixels above and
    /// below it. It draws no border, and hit objects can lie outside the field: the parser allows Y up to 512.
    private static let fieldPadding: CGFloat = 48
    private static let drawFieldOutline = false
    private static let fadeOutMs = 260.0
    /// osu!droid's HitWindow.MISS_WINDOW: how early an object can already be pressed.
    private static let missWindow = 400.0
    private static let followFactor = 2.4

    // The hit radius is the full 64 px of osu!droid's 128 px skin textures, but the drawn shapes are smaller. These
    // fractions of the hit radius were measured from the default skin and the droid source, not guessed:
    // hitcircleoverlay.png has its opaque ring between 52 and 60 px from the center (alpha row at y = 64), and
    // GameplaySlider sets the slider body radius to sliderBodyWidth 61 * scale and the border to 5.2 * scale
    // (DrawLinePath uses the width as a radius).
    private static let circleOuterFraction: CGFloat = 60.0 / 64.0
    private static let circleRingFraction: CGFloat = 8.0 / 64.0
    private static let sliderBodyOuterFraction: CGFloat = 61.0 / 64.0
    private static let sliderBorderFraction: CGFloat = 5.2 / 64.0

    private let fallbackColors: [Color] = [
        Color(red: 1.0, green: 0.4, blue: 0.4), Color(red: 0.4, green: 0.8, blue: 1.0),
        Color(red: 0.5, green: 1.0, blue: 0.5), Color(red: 1.0, green: 0.85, blue: 0.4)
    ]

    var hasAudio: Bool { audio != nil }

    private let sounds = SoundBank()

    init(data: PlayfieldData, audio: AudioTrack? = nil) {
        self.data = data
        self.audio = audio
        sounds.preload(Set(data.objects.flatMap { $0.headSamples + $0.events.flatMap { $0.samples } }))
        self.objects = data.objects.map(RuntimeObject.init)
        let first = data.objects[0]
        self.baseTime = min(0, first.time - first.preempt * GameEngine.maxApproachScale) - 500
        self.time = baseTime
        self.lastEndTime = data.objects.map { $0.endTime }.max() ?? 0
    }

    func stopAudio() {
        audio?.stop()
        audioStarted = false
    }

    func restart() {
        stopAudio()
        objects = data.objects.map(RuntimeObject.init)
        time = baseTime
        startUptime = nil
        cursor = 0
        finished = false
        combo = 0
        maxCombo = 0
        count300 = 0
        count100 = 0
        count50 = 0
        countMiss = 0
        cursors.removeAll()
        lastOffset = nil
    }

    var accuracy: Double {
        let judged = count300 + count100 + count50 + countMiss
        guard judged > 0 else { return 1 }
        return Double(300 * count300 + 100 * count100 + 50 * count50) / Double(300 * judged)
    }

    // MARK: Layout

    /// Maps the 512x384 osu!pixel field onto the screen like osu!droid: one osu!pixel is height / 480 screen points
    /// and the field is centered on the whole screen, not only on the safe area. `size` is the view size inside the
    /// safe area, so the insets are added back and the origin is shifted by the leading and top inset.
    func updateLayout(size: CGSize, insets: EdgeInsets) {
        let screenWidth = size.width + insets.leading + insets.trailing
        let screenHeight = size.height + insets.top + insets.bottom
        let width = GameEngine.fieldWidth + 2 * GameEngine.fieldPadding
        let height = GameEngine.fieldHeight + 2 * GameEngine.fieldPadding
        scale = max(0.1, min(screenWidth / width, screenHeight / height))
        origin = CGPoint(
            x: (screenWidth - GameEngine.fieldWidth * scale) / 2 - insets.leading,
            y: (screenHeight - GameEngine.fieldHeight * scale) / 2 - insets.top
        )
    }

    private func toScreen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + point.x * scale, y: origin.y + point.y * scale)
    }

    private func toField(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale)
    }

    // MARK: Clock and rules

    func update(size: CGSize, insets: EdgeInsets) {
        updateLayout(size: size, insets: insets)

        let uptime = ProcessInfo.processInfo.systemUptime
        let start = startUptime ?? uptime
        startUptime = start

        if let previous = lastFrameUptime, uptime > previous {
            let instant = 1 / (uptime - previous)
            fps = fps == 0 ? instant : fps * 0.95 + instant * 0.05
        }
        lastFrameUptime = uptime

        var newTime = baseTime + (uptime - start) * 1000
        if let audio = audio, !finished {
            if !audioStarted && newTime >= 0 {
                audio.play()
                audioStarted = true
            } else if audioStarted && audio.isPlaying {
                let audioTime = audio.positionMs
                if abs(audioTime - newTime) > GameEngine.audioResyncMs {
                    startUptime = uptime - (audioTime - baseTime) / 1000
                    newTime = audioTime
                }
            }
        }
        let delta = max(0, min(100, newTime - time))
        time = newTime

        guard !finished else { return }
        if auto { runAutoplay() }
        process(delta: delta)

        if time > lastEndTime + 1000 {
            finished = true
            stopAudio()
        }
    }

    private func process(delta: Double) {
        while cursor < objects.count && objects[cursor].judgement != .none { cursor += 1 }

        var index = cursor
        while index < objects.count && objects[index].data.time <= time + 1 {
            let object = objects[index]
            index += 1
            guard object.judgement == .none else { continue }
            let d = object.data

            switch d.type {
            case 0:
                if time > d.time + data.mehWindow { judge(object, .miss, breaksCombo: true) }
            case 1:
                if !object.headDone && time > d.time + data.mehWindow {
                    object.headDone = true
                    combo = 0
                }
                processSliderEvents(object)
                if time >= d.endTime { finishSlider(object) }
            case 2:
                if time >= d.endTime { finishSpinner(object) }
            default:
                break
            }
        }
    }

    /// Judges the ticks, repeats and tail whose time has come: each one is hit when a finger is on the slider ball at
    /// that moment, which adds to the combo and plays its sound; otherwise it breaks the combo.
    private func processSliderEvents(_ object: RuntimeObject) {
        let d = object.data
        while object.eventIndex < d.events.count && d.events[object.eventIndex].time <= time {
            let event = d.events[object.eventIndex]
            object.eventIndex += 1

            let ball = object.sliderPosition(at: event.time)
            let followRadius = d.radius * GameEngine.followFactor
            if auto || cursors.values.contains(where: { distance($0.position, ball) <= followRadius }) {
                object.eventHits += 1
                combo += 1
                maxCombo = max(maxCombo, combo)
                sounds.play(event.samples)
            } else {
                combo = 0
            }
        }
    }

    /// A slider is judged by how many of its elements (head, ticks, repeats and tail) were hit: all is 300, at least
    /// half is 100, any is 50 and none is a miss.
    private func finishSlider(_ object: RuntimeObject) {
        processSliderEvents(object)

        let total = object.data.events.count + 1
        let hits = object.eventHits + (object.headHit ? 1 : 0)
        let result: Judgement = hits == total ? .great : hits * 2 >= total ? .ok : hits > 0 ? .meh : .miss
        judge(object, result, breaksCombo: false)
    }

    private func finishSpinner(_ object: RuntimeObject) {
        let ratio = object.spun / requiredSpin(object)
        let result: Judgement = ratio >= 1 ? .great : ratio >= 0.6 ? .ok : ratio >= 0.3 ? .meh : .miss
        judge(object, result, breaksCombo: true)
    }

    private func requiredSpin(_ object: RuntimeObject) -> Double {
        let seconds = (object.data.endTime - object.data.time) / 1000
        return 2 * Double.pi * max(1, seconds * 2)
    }

    private func judge(_ object: RuntimeObject, _ result: Judgement, breaksCombo: Bool) {
        object.judgement = result
        object.judgedAt = time
        object.headDone = true

        switch result {
        case .great: count300 += 1
        case .ok: count100 += 1
        case .meh: count50 += 1
        case .miss: countMiss += 1
        case .none: break
        }

        if breaksCombo {
            if result == .miss {
                combo = 0
            } else {
                combo += 1
                maxCombo = max(maxCombo, combo)
            }
        }
    }

    private func runAutoplay() {
        var index = cursor
        while index < objects.count && objects[index].data.time <= time {
            let object = objects[index]
            index += 1
            guard object.judgement == .none else { continue }

            switch object.data.type {
            case 0:
                judge(object, .great, breaksCombo: true)
                sounds.play(object.data.headSamples)
            case 1:
                if !object.headDone {
                    object.headDone = true
                    object.headHit = true
                    combo += 1
                    maxCombo = max(maxCombo, combo)
                    sounds.play(object.data.headSamples)
                }
            case 2:
                object.spun = requiredSpin(object)
            default:
                break
            }
        }
    }

    // MARK: Input

    /// Gameplay time of a moment given as system uptime. A press is timed when the finger landed (UITouch.timestamp),
    /// not when the frame that handles it runs, like osu!droid's CursorEvent.getHitTime.
    private func gameTime(atUptime uptime: TimeInterval) -> Double {
        guard let start = startUptime else { return time }
        return baseTime + (min(uptime, ProcessInfo.processInfo.systemUptime) - start) * 1000
    }

    /// Whether a press by `presser` lands on `object`: either the pressing finger is on the object, or any other
    /// finger that is held down is. This is osu!droid's rule (`GameObject.isPressOnObject`), which lets one finger
    /// aim while the others only tap.
    private func pressLands(on object: RuntimeObject, by presser: TouchCursor) -> Bool {
        let radius = object.data.radius
        if distance(presser.position, object.start) <= radius { return true }
        return cursors.values.contains { $0 !== presser && distance($0.position, object.start) <= radius }
    }

    func touchDown(id: Int, at location: CGPoint, timestamp: TimeInterval) {
        guard cursors[id] == nil, cursors.count < GameEngine.maxCursors else { return }

        pressCount += 1
        let pressing = TouchCursor(position: toField(location), pressOrder: pressCount)
        cursors[id] = pressing
        guard !auto, !finished else { return }

        let now = gameTime(atUptime: timestamp)
        var index = cursor
        while index < objects.count {
            let object = objects[index]
            index += 1
            if object.judgement != .none || object.headDone || object.data.type == 2 { continue }

            let offset = now - object.data.time
            // Like osu!droid, an object can be pressed up to 400 ms early, and a press outside the 50 window counts
            // as a miss on that object instead of being ignored.
            if offset < -GameEngine.missWindow { return }
            guard pressLands(on: object, by: pressing) else { return }

            lastOffset = offset
            let absolute = abs(offset)
            let result: Judgement = absolute <= data.greatWindow ? .great
                : absolute <= data.okWindow ? .ok
                : absolute <= data.mehWindow ? .meh : .miss
            if result == .miss {
                if object.data.type == 0 {
                    judge(object, .miss, breaksCombo: true)
                } else {
                    object.headDone = true
                    combo = 0
                }
                return
            }

            sounds.play(object.data.headSamples)
            if object.data.type == 0 {
                judge(object, result, breaksCombo: true)
            } else {
                object.headDone = true
                object.headHit = true
                combo += 1
                maxCombo = max(maxCombo, combo)
            }
            return
        }
    }

    func touchMove(id: Int, to location: CGPoint) {
        guard let moving = cursors[id] else { return }
        moving.position = toField(location)
        guard !auto else { return }

        let center = CGPoint(x: GameEngine.fieldWidth / 2, y: GameEngine.fieldHeight / 2)
        let angle = Double(atan2(moving.position.y - center.y, moving.position.x - center.x))
        defer { moving.lastAngle = angle }
        guard let previous = moving.lastAngle else { return }

        var change = angle - previous
        if change > Double.pi { change -= 2 * Double.pi }
        if change < -Double.pi { change += 2 * Double.pi }

        var index = cursor
        while index < objects.count && objects[index].data.time <= time {
            let object = objects[index]
            index += 1
            if object.data.type == 2 && object.judgement == .none && time <= object.data.endTime {
                object.spun += abs(change)
            }
        }
    }

    func touchUp(id: Int) {
        cursors[id] = nil
    }

    func cancelTouches() {
        cursors.removeAll()
    }

    private func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        Double(hypot(a.x - b.x, a.y - b.y))
    }

    // MARK: Drawing

    private func comboColor(_ object: RuntimeObject) -> Color {
        guard !data.comboColors.isEmpty else {
            return fallbackColors[abs(object.data.comboIndex) % fallbackColors.count]
        }
        let value = data.comboColors[abs(object.data.comboIndex) % data.comboColors.count]
        return Color(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    private func fadeIn(_ object: RuntimeObject) -> Double {
        let d = object.data
        return min(1, max(0, (time - (d.time - preempt(d))) / max(1, d.fadeIn)))
    }

    private func fadeOut(_ object: RuntimeObject) -> Double {
        guard object.judgement != .none else { return 1 }
        return max(0, 1 - (time - object.judgedAt) / GameEngine.fadeOutMs)
    }

    func draw(_ context: inout GraphicsContext, size: CGSize) {
        let field = CGRect(
            x: origin.x, y: origin.y,
            width: GameEngine.fieldWidth * scale, height: GameEngine.fieldHeight * scale
        )
        if GameEngine.drawFieldOutline {
            context.stroke(Path(field), with: .color(.white.opacity(0.12)), lineWidth: 1)
        }

        var visible: [RuntimeObject] = []
        for object in objects {
            let d = object.data
            if d.time - preempt(d) > time { break }
            if time > d.endTime + GameEngine.fadeOutMs { continue }
            if object.judgement != .none && time - object.judgedAt > GameEngine.fadeOutMs { continue }
            visible.append(object)
        }

        // Earlier objects are drawn last so they appear on top.
        for object in visible.reversed() {
            switch object.data.type {
            case 1: drawSlider(&context, object)
            case 2: drawSpinner(&context, object)
            default: drawCircle(&context, object)
            }
        }

        // Every finger has its own cursor; the first finger that was pressed is drawn larger and brighter.
        let held = cursors.values.sorted { $0.pressOrder < $1.pressOrder }
        for (position, cursor) in held.enumerated() {
            let point = toScreen(cursor.position)
            let size: CGFloat = position == 0 ? 44 : 32
            context.stroke(
                Path(ellipseIn: CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)),
                with: .color(.white.opacity(position == 0 ? 0.9 : 0.55)), lineWidth: 2
            )
        }
    }

    private func drawDisc(
        _ context: inout GraphicsContext, center: CGPoint, radius: CGFloat,
        color: Color, label: String?
    ) {
        // `radius` is the hit radius. The drawn disc is the ring's outer edge, a little inside it.
        let ring = radius * GameEngine.circleRingFraction
        let ringCenter = radius * GameEngine.circleOuterFraction - ring / 2
        let rect = CGRect(
            x: center.x - ringCenter, y: center.y - ringCenter, width: ringCenter * 2, height: ringCenter * 2
        )
        context.fill(Path(ellipseIn: rect), with: .color(color))
        context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: max(2, ring))
        if let label = label {
            context.draw(
                Text(label)
                    .font(.system(size: radius * GameEngine.circleOuterFraction * 0.9, weight: .semibold))
                    .foregroundColor(.white),
                at: center
            )
        }
    }

    private func drawApproach(_ context: inout GraphicsContext, _ object: RuntimeObject, center: CGPoint, radius: CGFloat) {
        let d = object.data
        guard time < d.time, object.headDone == false else { return }
        let progress = min(1, max(0, (time - (d.time - preempt(d))) / max(1, preempt(d))))
        // osu!droid starts the approach circle at 3x the circle size (GameplayHitCircle), not the 4x of osu!standard,
        // and shrinks it linearly. With no speed-changing mods the preempt ratio in that formula is 1.
        let approachRadius = radius * CGFloat(1 + 2 * (1 - progress))
        let rect = CGRect(
            x: center.x - approachRadius, y: center.y - approachRadius,
            width: approachRadius * 2, height: approachRadius * 2
        )
        context.stroke(Path(ellipseIn: rect), with: .color(comboColor(object)), lineWidth: max(2, radius * 0.07))
    }

    private func drawCircle(_ context: inout GraphicsContext, _ object: RuntimeObject) {
        let d = object.data
        let center = toScreen(object.start)
        var radius = CGFloat(d.radius) * scale * GameEngine.drawScale
        var alpha = fadeIn(object) * fadeOut(object)

        if object.judgement == .miss {
            alpha *= 0.6
        } else if object.judgement != .none {
            radius *= CGFloat(1 + 0.4 * (1 - fadeOut(object)))
        }

        context.opacity = alpha
        drawDisc(&context, center: center, radius: radius, color: comboColor(object), label: "\(d.indexInCombo + 1)")
        drawApproach(&context, object, center: center, radius: radius)
        context.opacity = 1
    }

    private func drawSlider(_ context: inout GraphicsContext, _ object: RuntimeObject) {
        let d = object.data
        let radius = CGFloat(d.radius) * scale * GameEngine.drawScale
        let alpha = fadeIn(object) * fadeOut(object)
        context.opacity = alpha

        if object.points.count >= 2 {
            var body = Path()
            body.addLines(object.points.map { toScreen($0) })
            let style = { (width: CGFloat) in StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
            let outer = radius * GameEngine.sliderBodyOuterFraction
            let border = radius * GameEngine.sliderBorderFraction
            context.stroke(body, with: .color(.white.opacity(0.9)), style: style(outer * 2))
            context.stroke(body, with: .color(Color(white: 0.12)), style: style((outer - border) * 2))
        }

        let head = toScreen(object.start)
        if !object.headDone || time < d.time {
            drawDisc(&context, center: head, radius: radius, color: comboColor(object), label: "\(d.indexInCombo + 1)")
            drawApproach(&context, object, center: head, radius: radius)
        }

        if time >= d.time && time <= d.endTime {
            let ball = toScreen(object.sliderPosition(at: time))
            let follow = radius * CGFloat(GameEngine.followFactor)
            context.stroke(
                Path(ellipseIn: CGRect(x: ball.x - follow, y: ball.y - follow, width: follow * 2, height: follow * 2)),
                with: .color(.white.opacity(0.8)), lineWidth: 3
            )
            drawDisc(&context, center: ball, radius: radius * 0.8, color: comboColor(object), label: nil)
        }
        context.opacity = 1
    }

    private func drawSpinner(_ context: inout GraphicsContext, _ object: RuntimeObject) {
        let d = object.data
        guard time >= d.time - preempt(d) else { return }

        let center = toScreen(CGPoint(x: GameEngine.fieldWidth / 2, y: GameEngine.fieldHeight / 2))
        let radius = 150 * scale
        let progress = min(1, object.spun / requiredSpin(object))
        context.opacity = fadeIn(object) * fadeOut(object)

        context.stroke(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
            with: .color(.white.opacity(0.5)), lineWidth: 3
        )
        let inner = radius * CGFloat(max(0.05, progress))
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2)),
            with: .color(.cyan.opacity(0.35))
        )
        context.opacity = 1
    }
}
