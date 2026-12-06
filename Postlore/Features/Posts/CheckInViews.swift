import SwiftUI

/// Top of "Add newer numbers" and the add flow: what this update can earn, and what it still needs.
struct CheckInBanner: View {
    let ready: CheckIns.Ready?
    /// The next milestone when nothing is open, so the creator knows when to come back.
    var next: (milestone: CheckInMilestone, date: Date)? = nil
    /// Why the numbers so far wouldn't earn it yet. Nil when they would.
    var hint: String?
    var timeZone: TimeZone = .current

    var body: some View {
        if let ready {
            HStack(alignment: .top, spacing: 12) {
                Text("+\(ready.amount)").font(.number(.subheadline)).monospacedDigit()
                    .frame(minWidth: 44, minHeight: 28).background(Capsule().fill(PL.sun))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(ready.milestone.label) check-in").font(.label(.subheadline))
                    Text(hint ?? "Ready to earn: these numbers include TikTok Studio detail.")
                        .font(.copy(.footnote)).foregroundStyle(hint == nil ? PL.up : PL.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.sun.opacity(0.18)))
            .accessibilityElement(children: .combine)
        } else if let next {
            Label("Next check-in: \(next.milestone.label), \(Fmt.day(next.date, tz: timeZone))", systemImage: "arrow.triangle.2.circlepath")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }
}

/// Shown while typing when a public count is far from what TikTok shows, before anything is saved.
struct PublicMismatchNote: View {
    let mismatches: [ReadingCheck.Mismatch]

    var body: some View {
        if !mismatches.isEmpty {
            Label {
                Text(mismatches.map { "\(Fmt.count($0.entered)) \($0.field.label) is far from the about \(Fmt.count($0.publicValue)) TikTok shows publicly" }
                    .joined(separator: "; ") + ". Check for a typo. If you save anyway, TikTok's count is used for \(mismatches.count == 1 ? "that number" : "those numbers").")
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(PL.down)
            }
            .font(.copy(.footnote)).foregroundStyle(PL.ink)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.downSoft))
        }
    }
}

extension CheckIns {
    /// When the post's next milestone opens.
    static func nextDate(_ post: Post, now: Date) -> (milestone: CheckInMilestone, date: Date)? {
        guard let m = CheckInMilestone.next(age: now.timeIntervalSince(post.publishedAt)) else { return nil }
        return (m, post.publishedAt.addingTimeInterval(m.age))
    }
}

extension PublicReading {
    init(_ stats: TikTokPublicStats) {
        self.init(recordedAt: stats.readAt, views: stats.views, likes: stats.likes, comments: stats.comments, shares: stats.shares, saves: stats.saves)
    }
}
