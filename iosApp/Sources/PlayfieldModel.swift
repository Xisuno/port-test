import OsuCore
import Foundation
import CoreGraphics

/// A slider tick (kind 0), repeat (1) or tail (2) after the head, with the samples to play when it is hit.
struct SliderEvent: Decodable {
    let time: Double
    let kind: Int
    let samples: [String]
}

struct PlayfieldObject: Decodable {
    let type: Int
    let time: Double
    let endTime: Double
    let x: Double
    let y: Double
    let newCombo: Bool
    let comboIndex: Int
    let indexInCombo: Int
    let preempt: Double
    let fadeIn: Double
    let radius: Double
    let spans: Int
    let path: [Double]
    let headSamples: [String]
    let events: [SliderEvent]
}

struct PlayfieldData: Decodable {
    let title: String
    let artist: String
    let version: String
    let creator: String
    let audioFilename: String
    let od: Double
    let ar: Double
    let cs: Double
    let greatWindow: Double
    let okWindow: Double
    let mehWindow: Double
    let comboColors: [Int]
    let objects: [PlayfieldObject]
}

struct PlayfieldError: Decodable {
    let error: String
}

enum PlayfieldLoadResult {
    case loaded(PlayfieldData)
    case failed(String)
}

/// Loads a beatmap through the shared Kotlin core and decodes the JSON it returns.
func loadPlayfield(path: String) -> PlayfieldLoadResult {
    let json = Data(PlayfieldExport.shared.load(path: path).utf8)
    let decoder = JSONDecoder()

    if let data = try? decoder.decode(PlayfieldData.self, from: json) {
        return data.objects.isEmpty ? .failed("This beatmap has no hit objects.") : .loaded(data)
    }
    if let failure = try? decoder.decode(PlayfieldError.self, from: json) {
        return .failed(failure.error)
    }
    return .failed("The core returned data the app could not decode.")
}

enum Judgement {
    case none, great, ok, meh, miss
}

/// Mutable play state of one hit object.
final class RuntimeObject {
    let data: PlayfieldObject
    let points: [CGPoint]
    let cumulative: [Double]
    var judgement: Judgement = .none
    var judgedAt: Double = 0
    /// True once the circle or slider head was hit or its window passed.
    var headDone = false
    var trackedMs: Double = 0
    /// True when the slider head was actually hit, not only when its window passed.
    var headHit = false
    /// Index of the next slider event to judge, and how many were tracked.
    var eventIndex = 0
    var eventHits = 0
    var spun: Double = 0

    init(_ data: PlayfieldObject) {
        self.data = data

        var pts: [CGPoint] = []
        var index = 0
        while index + 1 < data.path.count {
            pts.append(CGPoint(x: data.path[index], y: data.path[index + 1]))
            index += 2
        }

        var cum: [Double] = []
        var total = 0.0
        for (i, point) in pts.enumerated() {
            if i > 0 {
                total += Double(hypot(point.x - pts[i - 1].x, point.y - pts[i - 1].y))
            }
            cum.append(total)
        }

        self.points = pts
        self.cumulative = cum
    }

    var start: CGPoint { CGPoint(x: data.x, y: data.y) }

    var sliderLength: Double { cumulative.last ?? 0 }

    /// Position of the slider ball at [time], following repeats back and forth along the path.
    func sliderPosition(at time: Double) -> CGPoint {
        guard data.type == 1, points.count >= 2, sliderLength > 0 else { return start }

        let duration = data.endTime - data.time
        let progress = duration > 0 ? min(max((time - data.time) / duration, 0), 1) : 0
        let spans = max(1, data.spans)
        let spanProgress = progress * Double(spans)
        let span = min(Int(spanProgress), spans - 1)
        var local = spanProgress - Double(span)
        if span % 2 == 1 { local = 1 - local }

        let distance = local * sliderLength
        var low = 0
        var high = cumulative.count - 1
        while low < high - 1 {
            let mid = (low + high) / 2
            if cumulative[mid] <= distance { low = mid } else { high = mid }
        }

        let segment = cumulative[high] - cumulative[low]
        let weight = segment > 0 ? (distance - cumulative[low]) / segment : 0
        return CGPoint(
            x: points[low].x + (points[high].x - points[low].x) * CGFloat(weight),
            y: points[low].y + (points[high].y - points[low].y) * CGFloat(weight)
        )
    }
}
