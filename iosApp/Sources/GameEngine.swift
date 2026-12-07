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
    private(set) var maxCombo = 0
    private(set) var count300 = 0
    private(set) var count100 = 0
    private(set) var count50 = 0
    private(set) var countMiss = 0

    private let baseTime: Double
    private let lastEndTime: Double
    private var startWall: Date?
    private var cursor = 0
    private var touching = false
    private var touchPoint = CGPoint.zero
    private var lastAngle: Double?
    private var scale: CGFloat = 1
    private var origin = CGPoint.zero

    private static let fieldWidth: CGFloat = 512
    private static let fieldHeight: CGFloat = 384
    private static let fieldPadding: CGFloat = 40
    private static let fadeOutMs = 260.0
    private static let followFactor = 2.4

    private let fallbackColors: [Color] = [
        Color(red: 1.0, green: 0.4, blue: 0.4), Color(red: 0.4, green: 0.8, blue: 1.0),
        Color(red: 0.5, green: 1.0, blue: 0.5), Color(red: 1.0, green: 0.85, blue: 0.4)
    ]

    init(data: PlayfieldData) {
        self.data = data
        self.objects = data.objects.map(RuntimeObject.init)
        let first = data.objects[0]
        self.baseTime = min(0, first.time - first.preempt) - 500
        self.time = baseTime
        self.lastEndTime = data.objects.map { $0.endTime }.max() ?? 0
    }

    func restart() {
        objects = data.objects.map(RuntimeObject.init)
        time = baseTime
        startWall = nil
        cursor = 0
        finished = false
        combo = 0
        maxCombo = 0
        count300 = 0
        count100 = 0
        count50 = 0
        countMiss = 0
        touching = false
        lastAngle = nil
    }

    var accuracy: Double {
        let judged = count300 + count100 + count50 + countMiss
        guard judged > 0 else { return 1 }
        return Double(300 * count300 + 100 * count100 + 50 * count50) / Double(300 * judged)
    }

    // MARK: Layout

    /// Maps the 512x384 osu!pixel field into the view, keeping the 4:3 ratio and a margin around it.
    func updateLayout(size: CGSize) {
        let width = GameEngine.fieldWidth + 2 * GameEngine.fieldPadding
        let height = GameEngine.fieldHeight + 2 * GameEngine.fieldPadding
        scale = max(0.1, min(size.width / width, size.height / height))
        origin = CGPoint(
            x: (size.width - GameEngine.fieldWidth * scale) / 2,
            y: (size.height - GameEngine.fieldHeight * scale) / 2
        )
    }

    private func toScreen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + point.x * scale, y: origin.y + point.y * scale)
    }

    private func toField(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - origin.x) / scale, y: (point.y - origin.y) / scale)
    }

    // MARK: Clock and rules

    func update(now: Date, size: CGSize) {
        updateLayout(size: size)

        let wallStart = startWall ?? now
        startWall = wallStart

        let newTime = baseTime + now.timeIntervalSince(wallStart) * 1000
        let delta = max(0, min(100, newTime - time))
        time = newTime

        guard !finished else { return }
        if auto { runAutoplay() }
        process(delta: delta)

        if time > lastEndTime + 1000 { finished = true }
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
                if time >= d.time && time <= d.endTime {
                    let ball = object.sliderPosition(at: time)
                    let followRadius = d.radius * GameEngine.followFactor
                    if auto || (touching && distance(touchPoint, ball) <= followRadius) {
                        object.trackedMs += delta
                    }
                }
                if time >= d.endTime { finishSlider(object) }
            case 2:
                if time >= d.endTime { finishSpinner(object) }
            default:
                break
            }
        }
    }

    private func finishSlider(_ object: RuntimeObject) {
        let duration = max(1, object.data.endTime - object.data.time)
        let ratio = object.trackedMs / duration
        let result: Judgement = ratio >= 0.9 ? .great : ratio >= 0.6 ? .ok : ratio >= 0.3 ? .meh : .miss
        judge(object, result, breaksCombo: false)
        if result == .miss { combo = 0 }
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
            case 1:
                if !object.headDone {
                    object.headDone = true
                    combo += 1
                    maxCombo = max(maxCombo, combo)
                }
            case 2:
                object.spun = requiredSpin(object)
            default:
                break
            }
        }
    }

    // MARK: Input

    func touchDown(at location: CGPoint) {
        touching = true
        touchPoint = toField(location)
        lastAngle = nil
        guard !auto, !finished else { return }

        var index = cursor
        while index < objects.count {
            let object = objects[index]
            index += 1
            if object.judgement != .none || object.headDone || object.data.type == 2 { continue }

            let offset = time - object.data.time
            if offset < -data.mehWindow { return }
            guard distance(touchPoint, object.start) <= object.data.radius else { return }

            let absolute = abs(offset)
            let result: Judgement = absolute <= data.greatWindow ? .great
                : absolute <= data.okWindow ? .ok
                : absolute <= data.mehWindow ? .meh : .miss
            if result == .miss { return }

            if object.data.type == 0 {
                judge(object, result, breaksCombo: true)
            } else {
                object.headDone = true
                combo += 1
                maxCombo = max(maxCombo, combo)
            }
            return
        }
    }

    func touchMove(to location: CGPoint) {
        touchPoint = toField(location)
        guard touching, !auto else { return }

        let center = CGPoint(x: GameEngine.fieldWidth / 2, y: GameEngine.fieldHeight / 2)
        let angle = Double(atan2(touchPoint.y - center.y, touchPoint.x - center.x))
        defer { lastAngle = angle }
        guard let previous = lastAngle else { return }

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

    func touchUp() {
        touching = false
        lastAngle = nil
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
        return min(1, max(0, (time - (d.time - d.preempt)) / max(1, d.fadeIn)))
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
        context.stroke(Path(field), with: .color(.white.opacity(0.12)), lineWidth: 1)

        var visible: [RuntimeObject] = []
        for object in objects {
            let d = object.data
            if d.time - d.preempt > time { break }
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

        if touching {
            let point = toScreen(touchPoint)
            context.stroke(
                Path(ellipseIn: CGRect(x: point.x - 18, y: point.y - 18, width: 36, height: 36)),
                with: .color(.white.opacity(0.6)), lineWidth: 2
            )
        }
    }

    private func drawDisc(
        _ context: inout GraphicsContext, center: CGPoint, radius: CGFloat,
        color: Color, label: String?
    ) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: rect), with: .color(color))
        context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: max(2, radius * 0.09))
        if let label = label {
            context.draw(
                Text(label).font(.system(size: radius * 0.9, weight: .semibold)).foregroundColor(.white),
                at: center
            )
        }
    }

    private func drawApproach(_ context: inout GraphicsContext, _ object: RuntimeObject, center: CGPoint, radius: CGFloat) {
        let d = object.data
        guard time < d.time, object.headDone == false else { return }
        let progress = min(1, max(0, (time - (d.time - d.preempt)) / max(1, d.preempt)))
        let approachRadius = radius * CGFloat(1 + 3 * (1 - progress))
        let rect = CGRect(
            x: center.x - approachRadius, y: center.y - approachRadius,
            width: approachRadius * 2, height: approachRadius * 2
        )
        context.stroke(Path(ellipseIn: rect), with: .color(comboColor(object)), lineWidth: max(2, radius * 0.07))
    }

    private func drawCircle(_ context: inout GraphicsContext, _ object: RuntimeObject) {
        let d = object.data
        let center = toScreen(object.start)
        var radius = CGFloat(d.radius) * scale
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
        let radius = CGFloat(d.radius) * scale
        let alpha = fadeIn(object) * fadeOut(object)
        context.opacity = alpha

        if object.points.count >= 2 {
            var body = Path()
            body.addLines(object.points.map { toScreen($0) })
            let style = { (width: CGFloat) in StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round) }
            context.stroke(body, with: .color(.white.opacity(0.9)), style: style(radius * 2))
            context.stroke(body, with: .color(Color(white: 0.12)), style: style(radius * 2 * 0.86))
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
        guard time >= d.time - d.preempt else { return }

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
