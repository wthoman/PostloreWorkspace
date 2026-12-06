import Foundation
import Vision

enum PostloreImportMetric: String, CaseIterable, Identifiable, Sendable {
    case views = "Video views"
    case likes = "Likes"
    case comments = "Comments"
    case shares = "Shares"
    case saves = "Saves"
    case averageWatchTime = "Average watch time"
    case completion = "Watched full video"
    case skipRate = "Skip rate"
    case totalPlayTime = "Total play time"
    case followers = "New followers"
    case duration = "Video duration"
    case forYou = "For You"
    case profile = "Personal profile"
    case search = "Search"
    case following = "Following"
    case otherTraffic = "Other traffic"

    var id: String { rawValue }

    var aliases: [String] {
        switch self {
        case .views:
            return ["video views", "post views", "views"]
        case .likes:
            return ["likes", "like count"]
        case .comments:
            return ["comments", "comment count"]
        case .shares:
            return ["shares", "share count"]
        case .saves:
            return ["saves", "favorites", "favourites", "bookmarks"]
        case .averageWatchTime:
            return ["average watch time", "avg. watch time", "avg watch time"]
        case .completion:
            return ["watched full video", "full video watched", "completion rate"]
        case .skipRate:
            return ["skip rate", "skipped", "swiped away", "swipe away rate"]
        case .totalPlayTime:
            return ["total play time", "total watch time"]
        case .followers:
            return ["new followers", "followers gained"]
        case .duration:
            return ["video duration", "video length", "duration"]
        case .forYou:
            return ["for you", "for you feed"]
        case .profile:
            return ["personal profile", "profile"]
        case .search:
            return ["search"]
        case .following:
            return ["following", "following feed"]
        case .otherTraffic:
            return ["other traffic", "others", "other"]
        }
    }

    var isTraffic: Bool {
        switch self {
        case .forYou, .profile, .search, .following, .otherTraffic:
            return true
        default:
            return false
        }
    }

    var isPercent: Bool {
        self == .completion || self == .skipRate || isTraffic
    }

    var isTime: Bool {
        self == .averageWatchTime
        || self == .totalPlayTime
        || self == .duration
    }

    var unit: String {
        isPercent ? "%" : (isTime ? "seconds" : "")
    }

    func normalized(
        _ raw: String,
        fromOCR: Bool = false
    ) -> String? {

        let s = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard !s.isEmpty else {
            return nil
        }

        let numeric = #"[0-9]+(?:\.[0-9]+)?"#

        func matches(
            _ value: String,
            _ pattern: String
        ) -> Bool {
            value.range(
                of: pattern,
                options: .regularExpression
            ) != nil
        }

        func format(_ n: Double) -> String? {
            guard n.isFinite,
                  n >= 0,
                  n <= 1_000_000_000_000_000 else {
                return nil
            }

            if n.rounded() == n {
                return String(Int64(n))
            }

            return String(n)
        }

        // Percentages

        if isPercent {
            if fromOCR && !s.hasSuffix("%") {
                return nil
            }

            let t = s
                .replacingOccurrences(of: "%", with: "")
                .trimmingCharacters(in: .whitespaces)

            guard matches(t, "^" + numeric + "$"),
                  let n = Double(t),
                  n <= 100 else {
                return nil
            }

            return format(n)
        }

        // Time values

        if isTime {
            if matches(s, #"^\d{1,4}:\d{2}(?::\d{2})?$"#) {

                let parts = s
                    .split(separator: ":")
                    .compactMap { Double($0) }

                guard parts.dropFirst().allSatisfy({
                    $0 < 60
                }) else {
                    return nil
                }

                return format(
                    parts.reduce(0) {
                        $0 * 60 + $1
                    }
                )
            }

            let compact = s.replacingOccurrences(
                of: " ",
                with: ""
            )

            if matches(
                compact,
                #"^(?:\d+(?:\.\d+)?h)?(?:\d+(?:\.\d+)?m)?(?:\d+(?:\.\d+)?s)?$"#
            ), !compact.isEmpty {

                let regex = try? NSRegularExpression(
                    pattern: #"(\d+(?:\.\d+)?)([hms])"#
                )

                let ns = compact as NSString

                let hits = regex?.matches(
                    in: compact,
                    range: NSRange(
                        location: 0,
                        length: ns.length
                    )
                ) ?? []

                guard !hits.isEmpty else {
                    return nil
                }

                var seconds = 0.0

                for hit in hits {
                    guard let n = Double(
                        ns.substring(with: hit.range(at: 1))
                    ) else {
                        return nil
                    }

                    let u = ns.substring(
                        with: hit.range(at: 2)
                    )

                    seconds += n * (
                        u == "h"
                        ? 3600
                        : (u == "m" ? 60 : 1)
                    )
                }

                return format(seconds)
            }

            guard !fromOCR,
                  matches(s, "^" + numeric + "$"),
                  let n = Double(s) else {
                return nil
            }

            return format(n)
        }

        // Standard numbers and abbreviated counts

        let compact = s.replacingOccurrences(
            of: " ",
            with: ""
        )

        guard matches(
            compact,
            #"^(?:\d{1,3}(?:,\d{3})+|\d+)(?:\.\d+)?[kmb]?$"#
        ) else {
            return nil
        }

        let multiplier: Double

        switch compact.last {
        case "k":
            multiplier = 1_000
        case "m":
            multiplier = 1_000_000
        case "b":
            multiplier = 1_000_000_000
        default:
            multiplier = 1
        }

        let digits = (
            multiplier == 1
            ? compact
            : String(compact.dropLast())
        )
        .replacingOccurrences(of: ",", with: "")

        guard let n = Double(digits) else {
            return nil
        }

        let result = n * multiplier

        guard multiplier != 1
                || result.rounded() == result else {
            return nil
        }

        return format(result.rounded())
    }
}

// MARK: OCR Models

struct PostloreOCRLine: Sendable {
    let text: String
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    var midX: Double {
        x + width / 2
    }

    var midY: Double {
        y + height / 2
    }
}

struct PostloreOCRResult: Sendable {
    let text: [String]
    let candidates: [PostloreImportMetric: [String]]
}

// MARK: Screenshot Parser

struct ScreenshotAnalyticsParser {

    static func recognizeText(
        from imageData: Data
    ) async throws -> [String] {

        try await recognizeLines(
            from: imageData
        ).map(\.text)
    }

    static func scan(
        from imageData: Data
    ) async throws -> PostloreOCRResult {

        let lines = try await recognizeLines(
            from: imageData
        )

        return PostloreOCRResult(
            text: lines.map(\.text),
            candidates: extract(from: lines)
        )
    }

    /// Every recognized line with its position (0–1, top-left origin).
    static func lines(from imageData: Data) async throws -> [PostloreOCRLine] {
        try await recognizeLines(from: imageData)
    }

    private static func recognizeLines(
        from imageData: Data
    ) async throws -> [PostloreOCRLine] {

        try await Task.detached(
            priority: .userInitiated
        ) {
            let request = VNRecognizeTextRequest()

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = false
            request.recognitionLanguages = ["en-US"]

            let handler = VNImageRequestHandler(
                data: imageData,
                options: [:]
            )

            try handler.perform([request])

            return (request.results ?? []).compactMap {
                observation -> PostloreOCRLine? in

                guard let candidate = observation
                    .topCandidates(1).first else {
                    return nil
                }

                let box = observation.boundingBox

                return PostloreOCRLine(
                    text: candidate.string,
                    x: Double(box.minX),
                    y: Double(1 - box.maxY),
                    width: Double(box.width),
                    height: Double(box.height)
                )
            }
        }.value
    }

    // MARK: Metric Extraction

    static func extract(
        from lines: [PostloreOCRLine]
    ) -> [PostloreImportMetric: [String]] {

        struct Label {
            let metric: PostloreImportMetric
            let line: PostloreOCRLine
            let suffix: String
        }

        let aliases = PostloreImportMetric.allCases
            .flatMap { metric in
                metric.aliases.map {
                    (metric, $0)
                }
            }
            .sorted {
                $0.1.count > $1.1.count
            }

        var labels: [Label] = []
        var values: [PostloreOCRLine] = []
        var results: [PostloreImportMetric: [String]] = [:]

        func add(
            _ value: String,
            to metric: PostloreImportMetric
        ) {
            if !(results[metric] ?? []).contains(value) {
                results[metric, default: []].append(value)
            }
        }

        let hasTrafficHeading = lines.contains {
            $0.text.lowercased().contains("traffic source")
        }

        for line in lines {

            let clean = line.text.trimmingCharacters(
                in: .whitespacesAndNewlines
            )

            let lower = clean.lowercased()

            if let (metric, alias) = aliases.first(
                where: { pair in

                    guard !pair.0.isTraffic
                            || hasTrafficHeading else {
                        return false
                    }

                    guard lower.hasPrefix(pair.1) else {
                        return false
                    }

                    let rest = lower.dropFirst(
                        pair.1.count
                    )

                    return rest.isEmpty
                        || rest.first?.isWhitespace == true
                        || rest.first == ":"
                }
            ) {

                let suffix = String(
                    clean.dropFirst(alias.count)
                )
                .trimmingCharacters(
                    in: CharacterSet.whitespacesAndNewlines
                        .union(
                            CharacterSet(charactersIn: ":")
                        )
                )

                labels.append(
                    Label(
                        metric: metric,
                        line: line,
                        suffix: suffix
                    )
                )

                if let value = metric.normalized(
                    suffix,
                    fromOCR: true
                ) {
                    add(value, to: metric)
                }

            } else {
                values.append(line)
            }
        }

        // Match nearby numbers to their metric labels.

        for value in values {

            let matches = labels.compactMap {
                label -> (Label, String, Double)? in

                guard label.suffix.isEmpty,
                      let number = label.metric.normalized(
                        value.text,
                        fromOCR: true
                      ) else {
                    return nil
                }

                let dx = abs(
                    value.x - label.line.x
                )

                let centerDX = abs(
                    value.midX - label.line.midX
                )

                let dy = value.y - (
                    label.line.y + label.line.height
                )

                let rightGap = value.x - (
                    label.line.x + label.line.width
                )

                let rowGap = abs(
                    value.midY - label.line.midY
                )

                if dy >= -0.012
                    && dy < 0.085
                    && (dx < 0.065 || centerDX < 0.045) {

                    return (
                        label,
                        number,
                        max(0, dy) + min(dx, centerDX) * 0.8
                    )
                }

                if rowGap < 0.018
                    && rightGap >= -0.008
                    && rightGap < 0.40 {

                    return (
                        label,
                        number,
                        rowGap + max(0, rightGap) * 0.35
                    )
                }

                return nil
            }
            .sorted {
                $0.2 < $1.2
            }

            guard let best = matches.first else {
                continue
            }

            if matches.count > 1
                && matches[1].0.metric != best.0.metric
                && matches[1].2 - best.2 < 0.025 {

                continue
            }

            add(best.1, to: best.0.metric)
        }

        return results
    }
}
