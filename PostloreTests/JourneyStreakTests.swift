import Testing
import Foundation
@testable import Postlore

/// Weekly progress and streak rules: local calendar, multiple posts per day, unfinished weeks,
/// target changes, and paused schedules.
@Suite struct JourneyStreakTests {
    private let hour: TimeInterval = 3600
    private let day: TimeInterval = 86_400

    private func data(tz: String = "UTC", target: Int = 2) -> PostloreData {
        var d = PostloreData()
        d.profile.schedule.timeZoneID = tz
        d.profile.schedule.postsPerWeek = target
        d.profile.schedule.isPaused = false
        return d
    }

    /// Monday 00:00 of the week `weeksAgo` before a fixed reference week, in the data's time zone.
    private func monday(_ d: PostloreData, weeksAgo: Int) -> Date {
        let cal = d.profile.schedule.calendar
        let ref = cal.dateInterval(of: .weekOfYear, for: Date(timeIntervalSince1970: 1_793_000_000))!.start
        return cal.date(byAdding: .weekOfYear, value: -weeksAgo, to: ref)!
    }

    private func post(_ d: inout PostloreData, at date: Date) {
        let i = d.posts.count
        d.posts.append(Post(title: "Post \(i)", publishedAt: date, url: nil, durationSeconds: 30, snapshots: [], source: .manual,
                            createdAt: date, fingerprint: "test-\(i)", recap: nil))
    }

    @Test func multiplePostsOnOneDayStayOnThatDay() {
        var d = data(target: 2)
        let mon = monday(d, weeksAgo: 0)
        post(&d, at: mon.addingTimeInterval(2 * day + 9 * hour))   // Wednesday morning
        post(&d, at: mon.addingTimeInterval(2 * day + 20 * hour))  // Wednesday evening
        let week = JourneyService.weeks(d, now: mon.addingTimeInterval(3 * day), count: 1).last!
        #expect(week.posts == 2)
        #expect(week.dayCounts == [0, 0, 2, 0, 0, 0, 0])
        #expect(week.activeDays == 1)
        #expect(week.state == .met, "Two posts on one day meet a target of two")
    }

    @Test func unfinishedWeekIsNeverMissed() {
        var d = data(target: 2)
        for w in 1...3 {
            post(&d, at: monday(d, weeksAgo: w).addingTimeInterval(1 * day))
            post(&d, at: monday(d, weeksAgo: w).addingTimeInterval(3 * day))
        }
        let now = monday(d, weeksAgo: 0).addingTimeInterval(2 * day) // Wednesday, nothing posted yet
        let current = JourneyService.currentWeek(d, now: now)!
        #expect(current.state == .inProgress)
        #expect(current.remaining == 2)
        let s = JourneyService.streak(d, now: now)
        #expect(s.current == 3, "An empty current week doesn't break the streak")
        #expect(s.best == 3)
        #expect(s.recentEligible == 3, "The unfinished week isn't counted either way")
    }

    @Test func currentWeekCountsOnceMet() {
        var d = data(target: 1)
        post(&d, at: monday(d, weeksAgo: 1).addingTimeInterval(day))
        post(&d, at: monday(d, weeksAgo: 0).addingTimeInterval(day))
        let s = JourneyService.streak(d, now: monday(d, weeksAgo: 0).addingTimeInterval(2 * day))
        #expect(s.current == 2)
    }

    @Test func missedWeekBreaksTheStreak() {
        var d = data(target: 1)
        post(&d, at: monday(d, weeksAgo: 4).addingTimeInterval(day))
        post(&d, at: monday(d, weeksAgo: 3).addingTimeInterval(day))
        // weeks 2 ago: nothing
        post(&d, at: monday(d, weeksAgo: 1).addingTimeInterval(day))
        let s = JourneyService.streak(d, now: monday(d, weeksAgo: 0).addingTimeInterval(hour))
        #expect(s.current == 1)
        #expect(s.best == 2)
        #expect(s.recentMet == 3)
        #expect(s.recentEligible == 4)
    }

    @Test func weeksFollowTheCreatorsLocalCalendar() {
        var d = data(tz: "America/Los_Angeles", target: 1)
        let mon = monday(d, weeksAgo: 0)
        post(&d, at: mon.addingTimeInterval(-30 * 60))  // Sunday 23:30 local: previous week
        post(&d, at: mon.addingTimeInterval(30 * 60))   // Monday 00:30 local: this week
        let weeks = JourneyService.weeks(d, now: mon.addingTimeInterval(hour), count: 2)
        #expect(weeks[0].posts == 1)
        #expect(weeks[0].dayCounts[6] == 1, "Sunday is the last day of the week")
        #expect(weeks[1].posts == 1)
        #expect(weeks[1].dayCounts[0] == 1)
    }

    @Test func raisingTheTargetKeepsFinishedWeeks() {
        var d = data(target: 1)
        for w in 1...3 { post(&d, at: monday(d, weeksAgo: w).addingTimeInterval(day)) }
        let now = monday(d, weeksAgo: 0).addingTimeInterval(day)
        let old = d.profile.schedule
        d.profile.schedule.postsPerWeek = 3
        JourneyService.recordScheduleChange(from: old, to: d.profile.schedule, now: now, data: &d)

        let weeks = JourneyService.weeks(d, now: now, count: 4)
        #expect(weeks[0...2].allSatisfy { $0.target == 1 && $0.state == .met }, "Finished weeks keep the target they had")
        #expect(weeks[3].target == 3)
        #expect(JourneyService.streak(d, now: now).current == 3)

        // Lowering it again later doesn't rewrite the earlier weeks either.
        let later = monday(d, weeksAgo: -1).addingTimeInterval(day)
        let mid = d.profile.schedule
        d.profile.schedule.postsPerWeek = 1
        JourneyService.recordScheduleChange(from: mid, to: d.profile.schedule, now: later, data: &d)
        let after = JourneyService.weeks(d, now: later, count: 5)
        #expect(after[3].target == 3, "Last week is judged against 3, the target in effect then")
        #expect(after[3].state == .missed)
    }

    @Test func pausedWeeksNeitherCountNorBreak() {
        var d = data(target: 1)
        post(&d, at: monday(d, weeksAgo: 3).addingTimeInterval(day))
        // Pause two weeks ago, resume last week.
        var s = d.profile.schedule
        s.isPaused = true
        JourneyService.recordScheduleChange(from: d.profile.schedule, to: s, now: monday(d, weeksAgo: 2).addingTimeInterval(hour), data: &d)
        d.profile.schedule = s
        s.isPaused = false
        JourneyService.recordScheduleChange(from: d.profile.schedule, to: s, now: monday(d, weeksAgo: 1).addingTimeInterval(hour), data: &d)
        d.profile.schedule = s
        post(&d, at: monday(d, weeksAgo: 1).addingTimeInterval(day))

        let now = monday(d, weeksAgo: 0).addingTimeInterval(hour)
        let weeks = JourneyService.weeks(d, now: now, count: 4)
        #expect(weeks[1].state == .paused)
        let streak = JourneyService.streak(d, now: now)
        #expect(streak.current == 2, "The paused week is skipped, not counted and not a break")
        #expect(streak.recentEligible == 2)
    }

    @Test func currentPausedWeekIsNotMissed() {
        var d = data(target: 2)
        post(&d, at: monday(d, weeksAgo: 1).addingTimeInterval(day))
        post(&d, at: monday(d, weeksAgo: 1).addingTimeInterval(2 * day))
        d.profile.schedule.isPaused = true
        let week = JourneyService.currentWeek(d, now: monday(d, weeksAgo: 0).addingTimeInterval(5 * day))!
        #expect(week.state == .paused)
    }

    @Test func noPostsMeansNoStreak() {
        let d = data()
        let s = JourneyService.streak(d, now: Date(timeIntervalSince1970: 1_793_000_000))
        #expect(s == StreakSummary(current: 0, best: 0, recentMet: 0, recentEligible: 0))
    }

    @Test func scheduleChangesThroughTheAppAreRecorded() async {
        await MainActor.run {
            let m = AppModel(store: nil, notifications: nil)
            m.updateProfile { $0.schedule.postsPerWeek = 5 }
            #expect(m.personal.targetHistory?.count == 2)
            #expect(m.personal.targetHistory?.first?.postsPerWeek == 3)
            #expect(m.personal.targetHistory?.last?.postsPerWeek == 5)
            m.updateProfile { $0.schedule.reminderHour = 9 }
            #expect(m.personal.targetHistory?.count == 2, "Unrelated schedule edits don't add history")
        }
    }
}
