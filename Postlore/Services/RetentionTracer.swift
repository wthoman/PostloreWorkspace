import CoreGraphics
import Foundation

/// Reads a retention graph from a TikTok Studio screenshot: axis labels give the scale, then the line
/// is followed column by column. Returns nil rather than guessing when the graph can't be read clearly.
enum RetentionTracer {
    /// A label value and where it sits on its axis, as a fraction of the image (top-left origin).
    struct Anchor: Equatable {
        var value: Double
        var position: Double
    }

    struct Result: Equatable {
        var points: [RetentionPoint]
        /// Share of the plot's columns where the line was found.
        var coverage: Double
        /// Traced positions as fractions of the image, for drawing over the screenshot.
        var overlay: [CGPoint]
        /// Longest time the x-axis labels or the video length cover.
        var durationSeconds: Double
    }

    // MARK: Axis labels

    /// Percent labels ("100%", "50 %") for the y-axis and time labels ("0:03", "12s") for the x-axis.
    /// Each axis keeps the largest group of labels lined up with each other.
    static func anchors(from lines: [PostloreOCRLine]) -> (y: [Anchor], x: [Anchor]) {
        var ys: [(Anchor, Double)] = []   // anchor + column it sits in
        var xs: [(Anchor, Double)] = []   // anchor + row it sits in
        for line in lines {
            let t = line.text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: " ", with: "")
            if let pct = percentLabel(t) {
                ys.append((Anchor(value: pct, position: line.midY), line.midX))
            } else if let sec = timeLabel(t) {
                xs.append((Anchor(value: sec, position: line.midX), line.midY))
            }
        }
        return (aligned(ys), aligned(xs))
    }

    /// "Skip rate 38.2%" on one line, or the label with its % value just beside or below it.
    static func skipRate(from lines: [PostloreOCRLine]) -> Double? {
        for label in lines where label.text.lowercased().contains("skip") || label.text.lowercased().contains("swiped away") {
            if let inline = firstPercent(in: label.text) { return inline }
            let near = lines.filter { $0.midY >= label.y - 0.01 && $0.midY <= label.y + label.height + 0.06 && $0.midX >= label.x - 0.05 && $0.text != label.text }
                .sorted { abs($0.midY - label.midY) + abs($0.x - label.x) * 0.3 < abs($1.midY - label.midY) + abs($1.x - label.x) * 0.3 }
            if let v = near.lazy.compactMap({ firstPercent(in: $0.text) }).first { return v }
        }
        return nil
    }

    private static func firstPercent(in text: String) -> Double? {
        guard let r = text.range(of: #"\d{1,3}(?:[.,]\d+)?\s?%"#, options: .regularExpression) else { return nil }
        let v = Double(text[r].replacingOccurrences(of: "%", with: "").replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
        return v.flatMap { $0 <= 100 ? $0 : nil }
    }

    static func percentLabel(_ t: String) -> Double? {
        guard t.hasSuffix("%"), let v = Double(t.dropLast()), v >= 0, v <= 100 else { return nil }
        return v
    }

    static func timeLabel(_ t: String) -> Double? {
        let parts = t.split(separator: ":")
        if parts.count == 2, parts[1].count == 2, let m = Int(parts[0]), let s = Int(parts[1]), m < 60, s < 60 { return Double(m * 60 + s) }
        if t.hasSuffix("s"), let s = Int(t.dropLast()), s >= 0, s < 3600 { return Double(s) }
        return nil
    }

    /// Keeps labels that share a column (y-axis) or row (x-axis), one per value.
    private static func aligned(_ items: [(Anchor, Double)]) -> [Anchor] {
        guard !items.isEmpty else { return [] }
        let groups = Dictionary(grouping: items) { Int(($0.1 * 25).rounded()) }
        let best = groups.values.max { $0.count < $1.count } ?? []
        var seen: Set<Double> = []
        return best.map(\.0).filter { seen.insert($0.value).inserted }.sorted { $0.position < $1.position }
    }

    // MARK: Tracing

    /// - Parameter fallbackDuration: the video length, used when the x-axis labels don't reach the end.
    static func trace(_ image: CGImage, yAnchors: [Anchor], xAnchors: [Anchor], fallbackDuration: Double?) -> Result? {
        guard let yMap = fit(yAnchors), let xMap = fit(xAnchors), let px = RGBAPixels(image) else { return nil }
        let w = Double(px.width), h = Double(px.height)
        // Pixel positions of 0s, the end, 100% and 0%.
        let maxLabel = xAnchors.map(\.value).max() ?? 0
        let duration = max(maxLabel, fallbackDuration ?? 0)
        guard duration > 0 else { return nil }
        func xPixel(_ sec: Double) -> Double { ((sec - xMap.intercept) / xMap.slope) * w }
        func yPixel(_ pct: Double) -> Double { ((pct - yMap.intercept) / yMap.slope) * h }
        let x0 = Int(max(0, min(xPixel(0), xPixel(duration))).rounded())
        let x1 = Int(min(w - 1, max(xPixel(0), xPixel(duration))).rounded())
        let yTop = Int(max(0, min(yPixel(100), yPixel(0)) - h * 0.01).rounded())
        let yBottom = Int(min(h - 1, max(yPixel(100), yPixel(0))).rounded())
        guard x1 - x0 >= 20, yBottom - yTop >= 20 else { return nil }

        guard let lineColor = dominantColor(px, x: x0...x1, y: yTop...yBottom) else { return nil }

        // The topmost run of the line's color in each column; its middle is the line.
        var columns: [(x: Int, y: Double)] = []
        for x in x0...x1 {
            var y = yTop
            while y <= yBottom, px.distance(x, y, lineColor) > 80 { y += 1 }
            guard y <= yBottom else { continue }
            var end = y
            while end + 1 <= yBottom, px.distance(x, end + 1, lineColor) <= 80 { end += 1 }
            columns.append((x, Double(y + end) / 2))
        }
        let coverage = Double(columns.count) / Double(x1 - x0 + 1)
        guard coverage >= 0.6, columns.count >= 10 else { return nil }

        // Median per time bin, so stray pixels don't make spikes.
        let bins = min(60, max(10, Int(duration * 2)))
        var buckets = [[Double]](repeating: [], count: bins)
        var overlay: [CGPoint] = []
        for c in columns {
            let sec = xMap.slope * (Double(c.x) / w) + xMap.intercept
            let pct = yMap.slope * (c.y / h) + yMap.intercept
            guard sec >= -0.5, sec <= duration + 0.5 else { continue }
            let b = min(bins - 1, max(0, Int(sec / duration * Double(bins))))
            buckets[b].append(min(100, max(0, pct)))
            overlay.append(CGPoint(x: Double(c.x) / w, y: c.y / h))
        }
        var points: [RetentionPoint] = []
        for (i, values) in buckets.enumerated() where !values.isEmpty {
            let sorted = values.sorted()
            points.append(RetentionPoint(second: (Double(i) + 0.5) / Double(bins) * duration, percent: sorted[sorted.count / 2]))
        }
        guard points.count >= 5 else { return nil }
        return Result(points: points, coverage: coverage, overlay: overlay, durationSeconds: duration)
    }

    /// Least-squares line from position to value. Needs two labels at different positions.
    static func fit(_ anchors: [Anchor]) -> (slope: Double, intercept: Double)? {
        guard anchors.count >= 2 else { return nil }
        let n = Double(anchors.count)
        let mx = anchors.map(\.position).reduce(0, +) / n
        let my = anchors.map(\.value).reduce(0, +) / n
        let sxx = anchors.reduce(0) { $0 + ($1.position - mx) * ($1.position - mx) }
        guard sxx > 1e-6 else { return nil }
        let slope = anchors.reduce(0) { $0 + ($1.position - mx) * ($1.value - my) } / sxx
        guard slope.isFinite, slope != 0 else { return nil }
        return (slope, my - slope * mx)
    }

    /// The most common strongly colored (not gray, not near white or black) color in the plot area.
    static func dominantColor(_ px: RGBAPixels, x: ClosedRange<Int>, y: ClosedRange<Int>) -> (Double, Double, Double)? {
        var counts: [Int: (n: Int, r: Double, g: Double, b: Double)] = [:]
        let stepX = max(1, x.count / 300), stepY = max(1, y.count / 300)
        for yy in stride(from: y.lowerBound, through: y.upperBound, by: stepY) {
            for xx in stride(from: x.lowerBound, through: x.upperBound, by: stepX) {
                let (r, g, b) = px.rgb(xx, yy)
                let hi = max(r, g, b), lo = min(r, g, b)
                guard hi - lo > 70, hi > 60, lo < 230 else { continue }
                let key = (Int(r) >> 5) << 6 | (Int(g) >> 5) << 3 | (Int(b) >> 5)
                var e = counts[key] ?? (0, 0, 0, 0)
                e.n += 1; e.r += r; e.g += g; e.b += b
                counts[key] = e
            }
        }
        guard let best = counts.values.max(by: { $0.n < $1.n }), best.n >= 15 else { return nil }
        return (best.r / Double(best.n), best.g / Double(best.n), best.b / Double(best.n))
    }
}

/// An image's pixels as 8-bit RGBA, for reading colors.
struct RGBAPixels {
    let width: Int
    let height: Int
    private let data: [UInt8]

    init?(_ image: CGImage) {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        width = w; height = h
        data = buffer
    }

    /// Row 0 is the top of the image.
    func rgb(_ x: Int, _ y: Int) -> (Double, Double, Double) {
        let i = (y * width + x) * 4
        return (Double(data[i]), Double(data[i + 1]), Double(data[i + 2]))
    }

    func distance(_ x: Int, _ y: Int, _ c: (Double, Double, Double)) -> Double {
        let (r, g, b) = rgb(x, y)
        return ((r - c.0) * (r - c.0) + (g - c.1) * (g - c.1) + (b - c.2) * (b - c.2)).squareRoot()
    }
}
