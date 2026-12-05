import Foundation

/// Parses what creators type from their analytics screens: "12.3K", "1,204", "1.2M", "0:34", "41%".
/// Ported and extended from the original Postlore web upload form.
enum MetricParser {
    enum ParseError: LocalizedError, Equatable {
        case notANumber(String)
        case outOfRange(String)

        var errorDescription: String? {
            switch self {
            case .notANumber(let field): "\(field) needs a number, like 1,204 or 12.3K."
            case .outOfRange(let field): "\(field) is outside the range it can be."
            }
        }
    }

    /// Blank input is `nil` (missing), never zero.
    static func count(_ raw: String, field: String) throws -> Int? {
        let s = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
        if s.isEmpty { return nil }
        let lower = s.lowercased()
        var multiplier = 1.0
        var numberPart = lower
        if lower.hasSuffix("k") { multiplier = 1_000; numberPart = String(lower.dropLast()) }
        else if lower.hasSuffix("m") { multiplier = 1_000_000; numberPart = String(lower.dropLast()) }
        guard let value = Double(numberPart.trimmingCharacters(in: .whitespaces)), value.isFinite else {
            throw ParseError.notANumber(field)
        }
        guard value >= 0 else { throw ParseError.outOfRange(field) }
        let result = (value * multiplier).rounded()
        guard result <= Double(Int32.max) else { throw ParseError.outOfRange(field) }
        return Int(result)
    }

    /// Accepts "34", "34s", "0:34", "1:05".
    static func seconds(_ raw: String, field: String) throws -> Double? {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "s", with: "")
        if s.isEmpty { return nil }
        if s.contains(":") {
            let parts = s.split(separator: ":").map { String($0) }
            guard parts.count == 2, let m = Double(parts[0]), let sec = Double(parts[1]), m >= 0, sec >= 0, sec < 60 else {
                throw ParseError.notANumber(field)
            }
            return m * 60 + sec
        }
        guard let v = Double(s), v.isFinite else { throw ParseError.notANumber(field) }
        guard v >= 0, v <= 60 * 60 else { throw ParseError.outOfRange(field) }
        return v
    }

    /// Long durations such as total play time: "5400", "1:30:00", "90:00". No upper limit.
    static func longDuration(_ raw: String, field: String) throws -> Double? {
        let s = raw.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: ",", with: "")
        if s.isEmpty { return nil }
        let parts = s.split(separator: ":").map(String.init)
        if parts.count > 1 {
            guard parts.count <= 3, let nums = Optional(parts.compactMap(Double.init)), nums.count == parts.count,
                  nums.allSatisfy({ $0 >= 0 }) else { throw ParseError.notANumber(field) }
            return nums.reduce(0) { $0 * 60 + $1 }
        }
        let clean = s.replacingOccurrences(of: "s", with: "")
        guard let v = Double(clean), v.isFinite else { throw ParseError.notANumber(field) }
        guard v >= 0 else { throw ParseError.outOfRange(field) }
        return v
    }

    /// Accepts "41", "41%", "41.5". Returns 0...1.
    static func percent(_ raw: String, field: String) throws -> Double? {
        let s = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "")
        if s.isEmpty { return nil }
        guard let v = Double(s), v.isFinite else { throw ParseError.notANumber(field) }
        guard v >= 0, v <= 100 else { throw ParseError.outOfRange(field) }
        return v / 100
    }
}
