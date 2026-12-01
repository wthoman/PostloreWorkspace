import Foundation

enum Fmt {
    static func count(_ n: Int) -> String { count(Double(n)) }

    static func count(_ n: Double) -> String {
        guard n.isFinite else { return "—" }
        switch abs(n) {
        case 1_000_000...: return trim(n / 1_000_000) + "M"
        case 10_000...: return trim(n / 1_000) + "K"
        default: return Int(n.rounded()).formatted()
        }
    }

    private static func trim(_ v: Double) -> String {
        let s = String(format: "%.1f", v)
        return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
    }

    static func percent(_ fraction: Double, digits: Int = 0) -> String {
        guard fraction.isFinite else { return "—" }
        return String(format: "%.\(digits)f%%", fraction * 100)
    }

    static func seconds(_ s: Double) -> String {
        guard s.isFinite else { return "—" }
        if s < 60 { return String(format: s < 10 ? "%.1fs" : "%.0fs", s) }
        let m = Int(s) / 60, r = Int(s) % 60
        return String(format: "%d:%02d", m, r)
    }

    static func rate(_ v: Double) -> String {
        guard v.isFinite else { return "—" }
        return v < 10 ? String(format: "%.1f", v) : String(format: "%.0f", v)
    }

    static func value(_ v: Double, for metric: CompareMetric) -> String {
        switch metric {
        case .completionRate: percent(v)
        case .averageWatch: seconds(v)
        case .views: count(v)
        default: rate(v)
        }
    }

    static func value(_ v: Double, for kind: MetricKind) -> String {
        kind == .views ? count(v) : rate(v)
    }

    static func multiplier(_ r: Double) -> String {
        guard r.isFinite else { return "—" }
        return String(format: r < 10 ? "%.2f×" : "%.0f×", r)
    }

    /// Percent change for counts and rates; percentage points for fractions. Never mixes the two.
    static func change(_ c: MetricComparison) -> String? {
        if let pts = c.deltaPoints {
            return String(format: "%@%.0f pts", pts >= 0 ? "+" : "−", abs(pts))
        }
        guard let r = c.ratio else { return nil }
        let pct = (r - 1) * 100
        return String(format: "%@%.0f%%", pct >= 0 ? "+" : "−", abs(pct))
    }

    static func relative(_ date: Date, now: Date) -> String {
        if abs(date.timeIntervalSince(now)) < 60 { return "just now" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .full
        return f.localizedString(for: date, relativeTo: now)
    }

    static func day(_ date: Date, tz: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate("EEE MMM d")
        return f.string(from: date)
    }

    static func dayTime(_ date: Date, tz: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.timeZone = tz
        f.setLocalizedDateFormatFromTemplate("EEE MMM d j:mm")
        return f.string(from: date)
    }
}
