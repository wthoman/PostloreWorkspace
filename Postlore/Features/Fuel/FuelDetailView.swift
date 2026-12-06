import SwiftUI

/// What Fuel is, how much you have, how it's earned, what you did recently, and what it unlocks.
/// Amounts and rules come from `FuelRules` and the ledger, never from hand-typed copy.
struct FuelDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var showAll = false

    private var events: [FuelEvent] { model.data.fuelEvents.sorted { $0.createdAt > $1.createdAt } }
    private var total: Int { model.data.totalFuel }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Fuel") { dismiss() }
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    hero
                    thisWeek
                    rules.id("rules")
                    unlocks.id("unlocks")
                    activity.id("activity")
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .debugScroll(proxy)
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 16) {
                BoltMark().frame(width: 30, height: 42)
                    .frame(width: 72, height: 70)
                    .chunk(.sun, radius: 22, lip: 4)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(total)").font(.number(.largeTitle)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(total)))
                    Text("Fuel earned so far").font(.label(.subheadline)).foregroundStyle(PL.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            Text("Earned by posting toward your target, trying quests, and keeping your posts' numbers up to date. Views never change it, and it never goes down.")
                .font(.copy(.subheadline)).foregroundStyle(PL.ink.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: This week

    private var thisWeek: some View {
        let schedule = model.profile.schedule
        let week = FuelLedger.weekKey(model.now, calendar: schedule.calendar)
        let earnedPosts = FuelLedger.scheduleAwards(in: week, data: model.data)
        let cap = max(1, schedule.postsPerWeek)
        let left = max(0, cap - earnedPosts)
        let quest = model.data.activeQuest
        return VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Your next Fuel", subtitle: schedule.isPaused ? "Your schedule is paused. Posting still earns Fuel whenever you're ready." : nil)
            DataGroup {
                HStack(spacing: 12) {
                    IconSquare(symbol: FuelReason.postRecorded.symbol, tone: .lime, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(left > 0 ? "\(left) more post\(left == 1 ? "" : "s") can earn Fuel this week" : "This week's posting Fuel is earned")
                            .font(.label(.subheadline))
                        Text("\(earnedPosts) of \(cap) posts toward your weekly target")
                            .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 10)
                SegmentedProgress(filled: earnedPosts, total: cap, height: 12).padding(.bottom, 12)
                Hairline()
                HStack(spacing: 12) {
                    IconSquare(symbol: FuelReason.questAttempted.symbol, tone: .sun, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(quest.map { "Try “\(QuestLibrary.template($0.templateID).title)”" } ?? "No active quest").font(.label(.subheadline))
                        Text(quest == nil ? "Accept one from a recap to earn Fuel for trying it." : "Earns Fuel on your next post, whatever the results.")
                            .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 10)
                Hairline()
                upkeepRow
            }
            HStack(spacing: 10) {
                Button("Add a post") { model.sheet = .addPost }
                    .buttonStyle(ChunkyButtonStyle(tone: .lime, compact: true))
                if let quest {
                    Button("Open quest") { model.sheet = .quest(quest.id) }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
                } else if let latest = model.latestRecapPost {
                    Button("Latest recap") {
                        model.sheet = nil
                        model.select(.insights, popToRoot: true)
                        model.postsPath = [.post(latest.id)]
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
                }
            }
        }
    }

    private var upkeepRow: some View {
        let waiting = model.postsWaitingForUpdate()
        let checkIns = waiting.filter { $0.checkIn != nil }.count
        let left = CheckIns.upkeepLeft(now: model.now, data: model.data)
        return HStack(spacing: 12) {
            IconSquare(symbol: FuelReason.checkIn.symbol, tone: .sky, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(left == 0 ? "This week's update Fuel is earned"
                     : checkIns > 0 ? "\(checkIns) post\(checkIns == 1 ? " is" : "s are") ready for a check-in"
                     : waiting.isEmpty ? "No check-ins due right now" : "\(waiting.count) post\(waiting.count == 1 ? "" : "s") could use retention")
                    .font(.label(.subheadline))
                Text("\(FuelRules.weeklyUpkeepCap - left) of \(FuelRules.weeklyUpkeepCap) update Fuel this week")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    // MARK: Rules

    private var rules: some View {
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "How Fuel is earned")
            DataGroup {
                let infos = FuelRules.info(postsPerWeek: model.profile.schedule.postsPerWeek)
                ForEach(Array(infos.enumerated()), id: \.element.id) { i, rule in
                    if i > 0 { Hairline() }
                    HStack(alignment: .top, spacing: 12) {
                        Text("+\(rule.amount)")
                            .font(.number(.subheadline)).monospacedDigit()
                            .frame(minWidth: 44, minHeight: 28)
                            .background(Capsule().fill(PL.sun))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rule.reason.title).font(.label(.subheadline))
                            Text(rule.detail).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 10)
                    .accessibilityElement(children: .combine)
                }
            }
            Text("Check-ins pay once per milestone, so saving numbers again, correcting a typo, or deleting and re-adding a video never pays twice. Numbers far from TikTok's public counts don't earn Fuel.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    // MARK: Unlocks

    private var unlocks: some View {
        let all = AvatarWardrobe.unlockables()
        let unlocked = all.filter { $0.fuel <= total }
        let upcoming = all.filter { $0.fuel > total }
        return VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "What Fuel unlocks", subtitle: "Gear and outfits for your co-pilot. Unlocks are permanent.",
                       trailing: "\(unlocked.count) of \(all.count)")
            DataGroup {
                if let next = upcoming.first {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Next: \(next.name)").font(.label(.subheadline))
                            Spacer()
                            Text("\(next.fuel - total) to go").font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                        }
                        ProgressView(value: Double(total), total: Double(next.fuel))
                            .tint(PL.sunLip)
                            .accessibilityLabel("\(total) of \(next.fuel) Fuel toward \(next.name)")
                    }
                    .padding(.vertical, 12)
                    ForEach(upcoming.dropFirst().prefix(3)) { item in
                        Hairline()
                        HStack {
                            Image(systemName: "lock.fill").font(.caption).foregroundStyle(PL.inkFaint)
                            Text(item.name).font(.copy(.subheadline))
                            Text(item.kind).font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                            Spacer()
                            Text("\(item.fuel)").font(.label(.footnote)).monospacedDigit()
                        }
                        .padding(.vertical, 9)
                        .accessibilityElement(children: .combine)
                    }
                } else {
                    Text("Everything is unlocked. Nice.").font(.label(.subheadline)).padding(.vertical, 12)
                }
            }
            Button("Customize your co-pilot") { model.sheet = .avatar }
                .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
        }
    }

    // MARK: Activity

    private var activity: some View {
        let shown = showAll ? events : Array(events.prefix(6))
        return VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Recent activity", trailing: events.isEmpty ? nil : "\(events.count) rewards")
            if events.isEmpty {
                Text("Nothing yet. Add a post you published this week to earn your first Fuel.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
            } else {
                DataGroup {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, e in
                        if i > 0 { Hairline() }
                        HStack(spacing: 12) {
                            IconSquare(symbol: e.reason.symbol, tone: tone(e.reason), size: 34)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(e.reason.title).font(.label(.subheadline))
                                Text(e.note).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).lineLimit(1)
                                Text(Fmt.relative(e.createdAt, now: model.now)).font(.copy(.caption2)).foregroundStyle(PL.inkFaint)
                            }
                            Spacer(minLength: 6)
                            Text("+\(e.amount)").font(.number(.subheadline)).monospacedDigit()
                        }
                        .padding(.vertical, 9)
                        .accessibilityElement(children: .combine)
                    }
                }
                if events.count > 6 {
                    Button(showAll ? "Show less" : "Show all \(events.count)") { withAnimation(.snappy) { showAll.toggle() } }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
            }
        }
    }

    private func tone(_ r: FuelReason) -> Tone {
        switch r {
        case .postRecorded: .lime
        case .questAttempted: .sun
        case .comeback: .pink
        case .checkIn: .sky
        case .retentionAdded: .lavender
        }
    }
}
