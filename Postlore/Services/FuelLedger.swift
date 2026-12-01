import Foundation

/// Append-only Fuel ledger. Every reward has a dedupe key, so editing, retrying,
/// relaunching, or deleting and re-adding a post can never pay out twice.
/// Events are never removed, so earned Fuel never disappears.
enum FuelLedger {

    @discardableResult
    static func award(_ reason: FuelReason, amount: Int, key: String, now: Date, postID: UUID? = nil, questID: UUID? = nil,
                      periodKey: String? = nil, note: String, into data: inout PostloreData) -> FuelEvent? {
        guard amount > 0, !data.fuelEvents.contains(where: { $0.dedupeKey == key }) else { return nil }
        let event = FuelEvent(reason: reason, amount: amount, dedupeKey: key, createdAt: now, postID: postID,
                              questID: questID, periodKey: periodKey, note: note)
        data.fuelEvents.append(event)
        return event
    }

    static func weekKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: date)
        return "\(c.yearForWeekOfYear ?? 0)-W\(c.weekOfYear ?? 0)"
    }

    static func scheduleAwards(in week: String, data: PostloreData) -> Int {
        data.fuelEvents.filter { $0.reason == .postRecorded && $0.periodKey == week }.count
    }
}
