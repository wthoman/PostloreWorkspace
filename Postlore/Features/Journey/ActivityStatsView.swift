import SwiftUI

/// Lifetime effort numbers that don't need a main destination: Fuel, quests, comebacks, weeks met.
struct ActivityStatsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let d = model.data
        let tried = d.attempts.filter(\.tried).sorted { $0.recordedAt > $1.recordedAt }
        let comebacks = JourneyService.comebacks(d, now: model.now)
        let streak = JourneyService.streak(d, now: model.now)
        let weeks = allWeeks
        DetailPage(title: YouRoute.activity.title) {
            KPIGrid {
                KPITile(label: "Fuel earned", value: .value("\(d.totalFuel)"), caption: "Open activity") { model.sheet = .fuel }
                KPITile(label: "Posts recorded", value: .value("\(d.posts.count)"))
                KPITile(label: "Weeks met", value: .value("\(weeks.filter { $0.state == .met }.count)"), caption: "of \(weeks.filter { $0.state == .met || $0.state == .missed }.count) finished")
                KPITile(label: "Best streak", value: .value("\(streak.best)"), caption: streak.best == 1 ? "week" : "weeks")
                KPITile(label: "Quests tried", value: .value("\(tried.count)"))
                KPITile(label: "Comebacks", value: .value("\(comebacks.count)"), caption: "posted again after an Eclipse")
            }
            if !tried.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Quests tried")
                    Surface(padding: 0) {
                        ForEach(Array(tried.enumerated()), id: \.element.id) { i, a in
                            if i > 0 { Hairline().padding(.leading, 14) }
                            if let q = d.quest(a.questID), let post = d.post(a.postID) {
                                row(QuestLibrary.template(q.templateID).title, "On “\(post.title)”", Fmt.day(a.recordedAt, tz: model.profile.schedule.timeZone))
                            }
                        }
                    }
                }
            }
            if !comebacks.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    SectionTitle("Comebacks")
                    Surface(padding: 0) {
                        ForEach(Array(comebacks.enumerated()), id: \.element.id) { i, c in
                            if i > 0 { Hairline().padding(.leading, 14) }
                            row(c.triedQuest ? "Liftoff" : "Came back", "“\(c.eclipsePost.title)” → “\(c.returnPost.title)”",
                                Fmt.day(c.returnPost.publishedAt, tz: model.profile.schedule.timeZone))
                        }
                    }
                }
            }
        }
    }

    private var allWeeks: [WeekRecord] {
        let cal = model.profile.schedule.calendar
        guard let first = model.data.postsByDate.first?.publishedAt,
              let a = cal.dateInterval(of: .weekOfYear, for: first)?.start,
              let b = cal.dateInterval(of: .weekOfYear, for: model.now)?.start else { return [] }
        let n = (cal.dateComponents([.weekOfYear], from: a, to: b).weekOfYear ?? 0) + 1
        return JourneyService.weeks(model.data, now: model.now, count: n)
    }

    private func row(_ title: String, _ detail: String, _ trailing: String) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.label(.subheadline)).lineLimit(1)
                Text(detail).font(.copy(.caption)).foregroundStyle(PL.inkSoft).lineLimit(1)
            }
            Spacer(minLength: 6)
            Text(trailing).font(.copy(.caption)).foregroundStyle(PL.inkSoft)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
