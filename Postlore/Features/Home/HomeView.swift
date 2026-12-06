import SwiftUI
import Charts

/// Reading order: how the latest post is doing → the last 30 days at a glance → this week's posting →
/// the main takeaway → the experiment to run next. Each block links to the screen with the full detail.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                PageHeader(title: greeting)
                if model.data.posts.isEmpty {
                    FirstRunActions()
                } else {
                    let report = model.insights(InsightFilters(range: .days30, basis: .previousPeriod, format: .all, metric: .views))
                    LatestPostSection()
                    OverviewSection(report: report)
                    WeekSnapshot()
                    CheckInsSection().id("checkins")
                    if let top = report.insights.first {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionTitle("Takeaway")
                            Surface(padding: 0) { InsightRow(insight: top) }
                        }
                    }
                    NextMove().id("move")
                }
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .debugScroll(proxy)
        }
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var greeting: String {
        let name = model.personal.profile.creatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "Home" : "Hi, \(name)"
    }
}

// MARK: - Check-ins

/// Posts with Fuel waiting for an update: milestone check-ins first, then missing retention. Hidden when there's
/// nothing to earn, so it never nags.
struct CheckInsSection: View {
    @Environment(AppModel.self) private var model
    static let shown = 3

    var body: some View {
        let waiting = model.postsWaitingForUpdate()
        if !waiting.isEmpty {
            let total = min(waiting.reduce(0) { $0 + ($1.checkIn?.amount ?? $1.retentionFuel) },
                            CheckIns.upkeepLeft(now: model.now, data: model.data))
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "Check-ins") {
                    Text("+\(total) Fuel waiting").font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                }
                Surface(padding: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(waiting.prefix(Self.shown).enumerated()), id: \.element.post.id) { i, item in
                            if i > 0 { Hairline() }
                            row(item.post, checkIn: item.checkIn, retentionFuel: item.retentionFuel)
                        }
                        if waiting.count > Self.shown {
                            Hairline()
                            Text("\(waiting.count - Self.shown) more after these").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                                .padding(.horizontal, 14).padding(.vertical, 10)
                        }
                    }
                }
            }
        }
    }

    private func row(_ post: Post, checkIn: CheckIns.Ready?, retentionFuel: Int) -> some View {
        Button {
            model.sheet = checkIn != nil ? .editPost(post.id, .reading) : .retention(post.id)
        } label: {
            HStack(spacing: 12) {
                PostCover(post: post, width: 34, avatar: model.profile.avatar)
                VStack(alignment: .leading, spacing: 1) {
                    Text(post.title).font(.label(.subheadline)).lineLimit(1)
                    Text(checkIn.map { "\($0.milestone.label) check-in · TikTok Studio numbers" } ?? "Add its retention graph and skip rate")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft).lineLimit(1)
                }
                Spacer(minLength: 6)
                Text("+\(checkIn?.amount ?? retentionFuel)").font(.number(.footnote)).monospacedDigit()
                    .frame(minWidth: 36, minHeight: 24).background(Capsule().fill(PL.sun))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .foregroundStyle(PL.ink)
        .accessibilityHint(checkIn != nil ? "Opens Add newer numbers" : "Opens Add retention")
    }
}

// MARK: - Latest post

/// The newest post with a recap, in the same language as its dashboard, plus anything still pending.
struct LatestPostSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let latest = model.latestRecapPost
        let pending = model.pendingPost.flatMap { p in (latest.map { p.publishedAt > $0.publishedAt } ?? true) ? p : nil }
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Latest post") {
                if let latest {
                    Text(Fmt.relative(latest.publishedAt, now: model.now)).font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
            }
            if let pending { PendingNote(post: pending) }
            if let latest, let recap = model.recap(for: latest.id) {
                Button { model.homePath.append(.post(latest.id)) } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        PostIdentity(post: latest)
                        LoreBand(post: latest, recap: recap)
                        tiles(recap)
                        HStack {
                            Text("Full insights").font(.label(.footnote)).foregroundStyle(PL.violet)
                            Image(systemName: "chevron.right").font(.system(size: 10, weight: .heavy)).foregroundStyle(PL.violet)
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
                    .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(PressableStyle())
                .accessibilityHint("Opens this post's insights")
            }
        }
    }

    private func tiles(_ recap: RecapPresentation) -> some View {
        let metrics = Array(PostDashboard.headlineMetrics(signals: recap.signals, goal: recap.record.goal ?? model.profile.goal).prefix(3))
        return HStack(alignment: .top, spacing: 0) {
            ForEach(Array(metrics.enumerated()), id: \.element) { i, m in
                if i > 0 { Rectangle().fill(PL.hairline).frame(width: 1).padding(.vertical, 2) }
                if let c = recap.signals[m] {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(m.shortLabel).font(.label(.caption2)).foregroundStyle(PL.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                        Text(Fmt.value(c.current, for: m)).font(.number(.headline)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        if c.hasBaseline, let ch = Fmt.change(c) {
                            DeltaChip(text: ch, up: (c.ratio ?? 1) >= 1 || (c.deltaPoints ?? 0) > 0)
                        } else {
                            Text("No usual yet").font(.copy(.caption2)).foregroundStyle(PL.inkFaint)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, i == 0 ? 0 : 10)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct PendingNote: View {
    @Environment(AppModel.self) private var model
    let post: Post

    var body: some View {
        Button { model.homePath.append(.post(post.id)) } label: {
            HStack(spacing: 12) {
                PostCover(post: post, width: 40, avatar: model.profile.avatar)
                VStack(alignment: .leading, spacing: 2) {
                    Text(post.title).font(.label(.subheadline)).lineLimit(1)
                    Text("Recap \(Fmt.relative(Analytics.recapAvailableAt(post, config: model.config), now: model.now))")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
                Spacer(minLength: 6)
                if let m = post.latestMetrics {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Fmt.count(m.views)).font(.number(.subheadline)).monospacedDigit()
                        Text("views so far").font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                    }
                }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .heavy)).foregroundStyle(PL.inkFaint)
            }
            .foregroundStyle(PL.ink)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Overview

/// The last 30 days against the 30 before, with views per post as a small chart. Opens Insights.
struct OverviewSection: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        let goal = DashMetric.forGoal(model.profile.goal)
        let views = report.table.first { $0.metric == .views }
        let goalChange = report.table.first { $0.metric == goal }
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Last 30 days", term: .previousPeriod) {
                InlineLink(title: "Insights") { model.select(.insights) }
            }
            Button { model.select(.insights) } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 0) {
                        cell("Median views", views, metric: .views)
                        Rectangle().fill(PL.hairline).frame(width: 1)
                        cell(goal.chipTitle, goalChange, metric: goal).padding(.leading, 12)
                        Rectangle().fill(PL.hairline).frame(width: 1)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Posts").font(.label(.caption2)).foregroundStyle(PL.inkSoft)
                            Text("\(report.readings.count)").font(.number(.headline)).monospacedDigit()
                            Text(views.map { "\($0.comparison.count) before" } ?? "").font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 12)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if report.series.count >= 2 { sparkBars }
                    Text(footnote(views)).font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
            }
            .buttonStyle(PressableStyle())
            .accessibilityHint("Opens Insights")
        }
    }

    private var sparkBars: some View {
        let points = report.series
        return Chart(points) { p in
            BarMark(x: .value("Posted", p.date, unit: .day), y: .value("Views", p.value), width: .ratio(0.7))
                .foregroundStyle(p.typical.map { p.value >= $0 } ?? true ? PL.violet : PL.lavenderLip)
                .cornerRadius(3)
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .frame(height: 54)
        .accessibilityLabel("Views per post over the last 30 days, \(points.count) posts.")
    }

    private func cell(_ label: String, _ c: MetricChange?, metric: DashMetric) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.label(.caption2)).foregroundStyle(PL.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
            Text(c?.current.value.map(metric.format) ?? "—").font(.number(.headline)).monospacedDigit()
                .foregroundStyle(c?.current.value == nil ? PL.inkFaint : PL.ink).lineLimit(1).minimumScaleFactor(0.7)
            if let c, let t = c.changeText {
                DeltaChip(text: t, up: c.isUp)
            } else {
                Text(c?.current.value == nil ? "Not entered" : "Too few to compare").font(.copy(.caption2)).foregroundStyle(PL.inkFaint).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func footnote(_ c: MetricChange?) -> String {
        var s = "Vs the 30 days before"
        if !report.pending.isEmpty { s += " · \(report.pending.count) under a day old not counted" }
        if let c, !c.isComparable { s += " · changes need 3 posts each side" }
        return s
    }
}

// MARK: - This week

/// A compact link to Journey: weekly progress, posting days, and the streak.
struct WeekSnapshot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let week = JourneyService.currentWeek(model.data, now: model.now)
        let streak = JourneyService.streak(model.data, now: model.now)
        if let week {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "This week") {
                    InlineLink(title: "Journey") { model.select(.journey) }
                }
                Button { model.select(.journey) } label: {
                    HStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(week.posts) of \(week.target) posts").font(.number(.headline)).monospacedDigit()
                            Text(JourneyCopy.weekLine(week, paused: model.profile.schedule.isPaused)).font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                            if streak.current > 0 {
                                Label("\(streak.current)-week streak", systemImage: "flame.fill").font(.label(.caption)).foregroundStyle(PL.violet)
                                    .labelStyle(TightLabel())
                            }
                        }
                        Spacer(minLength: 8)
                        WeekDots(week: week, today: JourneyService.mondayIndex(model.now, calendar: model.profile.schedule.calendar), compact: true)
                    }
                    .foregroundStyle(PL.ink)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
                }
                .buttonStyle(PressableStyle())
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens Journey")
            }
        }
    }
}

// MARK: - Next move

struct NextMove: View {
    @Environment(AppModel.self) private var model
    @State private var acceptedTick = false

    var body: some View {
        let active = model.data.activeQuest
        let suggested = model.latestRecapPost.flatMap { model.data.quest($0.recap?.questID) }.flatMap { $0.status == .suggested ? $0 : nil }
        if let quest = active ?? suggested {
            let t = QuestLibrary.template(quest.templateID)
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: active != nil ? "Your experiment" : "Next experiment") {
                    if quest.evidence == .learning {
                        Text("Untested idea").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "flask.fill").foregroundStyle(PL.ink).frame(width: 34, height: 34)
                            .background(Circle().fill(PL.lime))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t.title).font(.display(.headline))
                            Text(t.action).font(.copy(.footnote)).foregroundStyle(PL.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: 8) {
                        if active != nil {
                            Button("Add the post") { model.sheet = .addPost }
                                .buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
                        } else {
                            Button("Accept") {
                                withAnimation(.snappy) { model.acceptQuest(quest.id) }
                                acceptedTick.toggle()
                            }
                            .buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
                        }
                        Button("Why this?") { model.sheet = .quest(quest.id) }
                            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
            }
            .foregroundStyle(PL.ink)
            .sensoryFeedback(.success, trigger: acceptedTick)
        }
    }
}

// MARK: - First run

/// An intentional empty state: what Postlore needs, and the one action that starts it.
struct FirstRunActions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            SceneFrame(outcome: nil) {
                AvatarScene(avatar: model.profile.avatar, outcome: nil, characterHeight: 0.62, kindOverride: .fresh).frame(height: 200)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Add your first post").font(.display(.title2))
                Text("Paste a TikTok link and its views. Postlore compares you only with yourself.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
            }
            Button("Add a TikTok post") { model.sheet = .addPost }.buttonStyle(.plLime)
        }
    }
}

#Preview("Full journey") {
    NavigationStack { HomeView() }.environment(AppModel.preview(.fullJourney))
}

#Preview("Empty") {
    NavigationStack { HomeView() }.environment(AppModel.preview(nil))
}
