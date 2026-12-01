import Foundation

/// Injected everywhere time matters so schedule logic and demo scenarios are reproducible.
protocol AppClock {
    var now: Date { get }
}

struct SystemClock: AppClock {
    /// Demo mode can move time forward to show recaps without waiting.
    var offset: TimeInterval = 0
    var now: Date { Date().addingTimeInterval(offset) }
}

struct FixedClock: AppClock {
    var now: Date
}
