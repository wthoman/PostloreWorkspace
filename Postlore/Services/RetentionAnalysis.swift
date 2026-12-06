import Foundation

/// Reads a retention curve against the transcript: how the hook did, and which moments lost or held viewers
/// unusually. Comparisons are against this creator's own earlier posts or the rest of this video, never
/// industry benchmarks.
struct RetentionAnalysis: Equatable {
    enum Verdict: Equatable {
        case strong, typical, weak
        var label: String {
            switch self {
            case .strong: "Strong hook"
            case .typical: "Typical hook"
            case .weak: "Weak hook"
            }
        }
    }

    struct Hook: Equatable {
        /// The hook window, normally the first 3 seconds.
        var end: Double
        /// What was said in it, from the transcript.
        var text: String?
        var kept: Double?
        var usualKept: Double?
        var skipRate: Double?
        var usualSkipRate: Double?
        /// Nil until there are enough earlier posts to compare with.
        var verdict: Verdict?
    }

    enum Kind: Equatable {
        /// Viewers left much faster than during the rest of the video.
        case drop
        /// Viewers stayed far better than during the rest of the video.
        case hold
        /// Retention went up: people rewatched or scrubbed back.
        case rewatch
    }

    struct Moment: Equatable, Identifiable {
        var kind: Kind
        var start: Double
        var end: Double
        var text: String?
        var startPercent: Double
        var endPercent: Double
        /// Points lost per second here, and the video's usual pace after the hook.
        var lossPerSecond: Double
        var typicalLossPerSecond: Double
        var id: Double { start }
        var change: Double { endPercent - startPercent }
    }

    var hook: Hook
    /// Most notable first, at most two of each kind.
    var moments: [Moment]
    /// Points lost per second after the hook, typical for this video.
    var typicalLossPerSecond: Double?

    static let hookSeconds: Double = 3
    /// Points either side of the usual before the hook is called strong or weak.
    static let verdictMargin: Double = 5

    static func analyze(post: Post, history: [Post]) -> RetentionAnalysis? {
        guard let curve = post.retention else { return nil }
        let hookEnd = min(hookSeconds, curve.durationSeconds)
        let lines = post.transcript?.lines ?? []

        // Hook: kept through the window and skip rate, each against the usual.
        let kept = curve.measured(at: hookEnd)
        let usualKept = RetentionCurve.usual({ $0.measured(at: min(hookSeconds, $0.durationSeconds)) }, for: post, history: history)?.value
        let usualSkip = RetentionCurve.usual({ $0.skipRate }, for: post, history: history)?.value
        var score = 0, compared = 0
        if let kept, let usualKept { compared += 1; score += kept >= usualKept + verdictMargin ? 1 : (kept <= usualKept - verdictMargin ? -1 : 0) }
        if let skip = curve.skipRate, let usualSkip { compared += 1; score += skip <= usualSkip - verdictMargin ? 1 : (skip >= usualSkip + verdictMargin ? -1 : 0) }
        let verdict: Verdict? = compared == 0 ? nil : (score > 0 ? .strong : (score < 0 ? .weak : .typical))
        let hookText = lines.filter { $0.start < hookEnd }.map(\.text).joined(separator: " ")
        let hook = Hook(end: hookEnd, text: hookText.isEmpty ? nil : hookText, kept: kept, usualKept: usualKept,
                        skipRate: curve.skipRate, usualSkipRate: usualSkip, verdict: verdict)

        guard curve.hasCurve else { return RetentionAnalysis(hook: hook, moments: [], typicalLossPerSecond: nil) }

        // Segments after the hook. A typed curve is only measured at its points, so it's read point to point and
        // tagged with whatever was said in between. A traced curve uses transcript lines, otherwise even slices.
        var segments: [(start: Double, end: Double, text: String?)]
        if curve.source == .manual {
            let pts = curve.points.filter { $0.second >= hookEnd - 0.5 }
            segments = zip(pts, pts.dropFirst()).map { a, b in
                let said = lines.filter { min($0.end, b.second) - max($0.start, a.second) >= 0.3 }.map(\.text).joined(separator: " ")
                return (a.second, b.second, said.isEmpty ? nil : said)
            }
        } else {
            segments = lines
                .filter { $0.end > hookEnd && $0.start < curve.durationSeconds }
                .map { (max($0.start, hookEnd), min($0.end, curve.durationSeconds), $0.text) }
        }
        if segments.isEmpty && curve.source == .screenshot {
            let span = curve.durationSeconds - hookEnd
            let n = max(1, min(8, Int(span / 2)))
            segments = (0..<n).map { i in (hookEnd + span * Double(i) / Double(n), hookEnd + span * Double(i + 1) / Double(n), nil) }
        }
        let measured: [Moment] = segments.compactMap { seg in
            guard seg.end - seg.start >= 0.6, let a = curve.measured(at: seg.start), let b = curve.measured(at: seg.end) else { return nil }
            return Moment(kind: .hold, start: seg.start, end: seg.end, text: seg.text, startPercent: a, endPercent: b,
                          lossPerSecond: (a - b) / (seg.end - seg.start), typicalLossPerSecond: 0)
        }
        guard measured.count >= 3 else { return RetentionAnalysis(hook: hook, moments: [], typicalLossPerSecond: nil) }
        let typical = median(measured.map(\.lossPerSecond))

        var drops: [Moment] = [], holds: [Moment] = [], rewatches: [Moment] = []
        for var m in measured {
            m.typicalLossPerSecond = typical
            if m.change >= 1 {
                m.kind = .rewatch; rewatches.append(m)
            } else if m.lossPerSecond >= max(typical * 2, typical + 1) && -m.change >= 3 {
                m.kind = .drop; drops.append(m)
            } else if typical > 0.3, m.lossPerSecond <= typical * 0.35, m.end - m.start >= 1.5 {
                m.kind = .hold; holds.append(m)
            }
        }
        drops.sort { $0.change < $1.change }
        rewatches.sort { $0.change > $1.change }
        holds.sort { ($0.end - $0.start) > ($1.end - $1.start) }
        let moments = Array(drops.prefix(2)) + Array(rewatches.prefix(1)) + Array(holds.prefix(2))
        return RetentionAnalysis(hook: hook, moments: moments, typicalLossPerSecond: typical)
    }

    private static func median(_ v: [Double]) -> Double {
        let s = v.sorted(); let m = s.count / 2
        return s.isEmpty ? 0 : (s.count % 2 == 0 ? (s[m - 1] + s[m]) / 2 : s[m])
    }

    /// The moment a transcript line belongs to, for marking lines in the full transcript.
    func moment(for line: TranscriptLine) -> Moment? {
        moments.first { line.start < $0.end && line.end > $0.start && abs(min(line.end, $0.end) - max(line.start, $0.start)) >= 0.3 }
    }
}
