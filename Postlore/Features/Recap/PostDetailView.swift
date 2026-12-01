import SwiftUI
import Charts

/// Opens a post's recap, or its pending state if the recap isn't ready yet.
struct PostDetailView: View {
    @Environment(AppModel.self) private var model
    let postID: UUID
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let post = model.data.post(postID) {
                if let recap = model.recap(for: postID) {
                    RecapView(recap: recap)
                } else {
                    PendingRecapView(post: post)
                }
            } else {
                EmptyStateView(title: "This post was removed", message: "It isn't in your history anymore.")
            }
        }
        .background(PL.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(PL.paper, for: .navigationBar)
        .toolbar {
            if model.data.post(postID) != nil {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { model.sheet = .editPost(postID) } label: { Label("Update numbers", systemImage: "square.and.pencil") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete post", systemImage: "trash") }
                    } label: {
                        Image(systemName: "ellipsis").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Post options")
                }
            }
        }
        .confirmationDialog("Delete this post?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete post", role: .destructive) { model.deletePost(postID) }
        } message: {
            Text("Its numbers and recap will be removed. Fuel you've earned stays.")
        }
    }
}

// MARK: - Pending

struct PendingRecapView: View {
    @Environment(AppModel.self) private var model
    let post: Post

    var body: some View {
        let at = Analytics.recapAvailableAt(post, config: model.config)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                AvatarScene(avatar: model.profile.avatar, outcome: nil, characterHeight: 0.58)
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                Text(post.title).font(.label(.subheadline)).foregroundStyle(PL.inkSoft)
                Text("Your recap opens \(Fmt.relative(at, now: model.now)).")
                    .font(.display(.title))
                Text("Postlore waits 24 hours so every post is compared at a similar age. It's our timing, not a sign your numbers are final.")
                    .font(.body).foregroundStyle(PL.ink.opacity(0.82))
                if let m = post.latestMetrics, let snap = post.latestSnapshot {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(Fmt.count(m.views)).font(.display(.title)).monospacedDigit()
                        Text("views so far, recorded \(Fmt.relative(snap.recordedAt, now: model.now))")
                            .font(.subheadline).foregroundStyle(PL.inkSoft)
                    }
                    .padding(.top, 4)
                }
                VStack(spacing: 10) {
                    Button("Update numbers") { model.sheet = .editPost(post.id) }
                        .buttonStyle(model.isDemo ? .plQuiet : .plInk)
                    if model.isDemo {
                        Button("Skip ahead a day") { withAnimation { model.skipAheadOneDay() } }
                            .buttonStyle(.plInk)
                        Text("Demo only. Moves the sample clock forward so you can read the recap now.")
                            .font(.footnote).foregroundStyle(PL.inkSoft)
                    }
                }
                .padding(.top, 8)
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 24)
        }
    }
}

// MARK: - Recap

struct RecapView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: RecapPresentation
    @State private var entrance: CGFloat = 0
    @State private var textIn = false
    @State private var acceptedTick = false

    private var outcome: RecapOutcome { recap.record.outcome }
    private var input: ClassificationInput { recap.input }

    var body: some View {
        Group {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    opening
                    if recap.post.recapIsOutdated { outdatedNote.padding(.top, 20) }
                    usualSection.id("usual").padding(.top, Space.section)
                    bestSection.id("best").padding(.top, Space.section)
                    suggestSection.id("suggest").padding(.top, Space.section)
                    nextMoveSection.id("move").padding(.top, Space.section)
                    if let checkIn = recap.checkIn { checkInSection(checkIn).id("checkin").padding(.top, Space.section) }
                    detailsSection.id("details").padding(.top, Space.section)
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { acceptBar }
            .onAppear {
                #if DEBUG
                let args = ProcessInfo.processInfo.arguments
                if let i = args.firstIndex(of: "-PLScroll"), i + 1 < args.count {
                    let target = args[i + 1]
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo(target, anchor: .top) }
                }
                #endif
            }
        }
        }
        .onAppear(perform: reveal)
        .sensoryFeedback(.impact(weight: .light), trigger: textIn)
        .sensoryFeedback(.success, trigger: acceptedTick)
    }

    /// Composed reveal: the environment is there, the character steps in, then the words settle.
    private func reveal() {
        guard entrance == 0 else { return }
        if reduceMotion {
            entrance = 1; textIn = true
        } else {
            withAnimation(.spring(duration: 0.6, bounce: 0.22).delay(0.1)) { entrance = 1 }
            withAnimation(.easeOut(duration: 0.45).delay(0.35)) { textIn = true }
        }
    }

    // MARK: Opening

    private var opening: some View {
        VStack(alignment: .leading, spacing: 18) {
            AvatarScene(avatar: model.profile.avatar, outcome: outcome, characterHeight: 0.6, groundLevel: 0.84, entrance: entrance)
                .frame(height: 320)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .accessibilityElement()
                .accessibilityLabel("Your co-pilot, \(AvatarMood.forOutcome(outcome).description)")

            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(recap.post.title).lineLimit(1)
                    Text("·")
                    Text(Fmt.day(recap.post.publishedAt, tz: model.profile.schedule.timeZone))
                    if recap.post.source == .sample { Text("· Sample") }
                }
                .font(.label(.subheadline))
                .foregroundStyle(PL.inkSoft)

                Text(headline)
                    .font(.display(.largeTitle))
                    .foregroundStyle(PL.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(line)
                    .font(.body)
                    .foregroundStyle(PL.ink.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
                if let prev = recap.record.previousOutcome {
                    Text("Updated with newer numbers. It was \(prev.label) before.")
                        .font(.footnote).foregroundStyle(PL.inkSoft)
                }
            }
            .opacity(textIn ? 1 : 0)
            .offset(y: textIn ? 0 : 8)
        }
    }

    private var headline: String {
        switch outcome {
        case .state(let s): "Your post entered \(s.title)."
        case .learningBaseline: "Postlore is still learning your usual."
        case .insufficientData: "There's nothing fair to compare yet."
        }
    }

    private var line: String {
        switch outcome {
        case .state(let s): s.line
        case .learningBaseline(let have, let need):
            "Lore States start after \(need) posts. You have \(have) earlier post\(have == 1 ? "" : "s"). Here's what this one shows so far."
        case .insufficientData:
            "Your earlier posts had zero for this number, so a comparison would be misleading."
        }
    }

    private var outdatedNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath").font(.body.weight(.semibold)).padding(.top, 2)
            VStack(alignment: .leading, spacing: 8) {
                Text("You've added newer numbers.").font(.body.weight(.semibold))
                Text("This recap stays as it was until you update it, so your history doesn't shift on its own.")
                    .font(.subheadline).foregroundStyle(PL.inkSoft)
                Button("Update recap") { withAnimation { model.updateRecap(recap.post.id) } }
                    .buttonStyle(PLButtonStyle(kind: .ink, fullWidth: false))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(PL.surface))
    }

    // MARK: Compared with your usual

    private var usualSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Compared with your usual")
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(input.ratio.map(Fmt.multiplier) ?? Fmt.value(input.currentValue, for: input.metric))
                        .font(.system(size: 52, weight: .bold, design: .serif))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                    Text(input.ratio == nil ? input.metric.shortTitle : "your usual \(input.metric.shortTitle)")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(PL.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                switch outcome {
                case .state:
                    Text("\(Fmt.value(input.currentValue, for: input.metric)) on this post, against a usual \(Fmt.value(input.baselineValue ?? 0, for: input.metric)).")
                        .font(.body)
                case .learningBaseline(let have, let need):
                    SegmentedProgress(filled: have, total: need).frame(maxWidth: 220).padding(.vertical, 4)
                    Text(have == 0 ? "Your first post sets the starting point."
                         : "Your \(have) earlier post\(have == 1 ? "" : "s") averaged \(Fmt.value(input.baselineValue ?? 0, for: input.metric)). Too few to call it a pattern.")
                        .font(.body)
                case .insufficientData:
                    EmptyView()
                }
                Text(baselineNote).font(.footnote).foregroundStyle(PL.inkSoft).padding(.top, 2)
                if let note = input.fallbackNote {
                    Text(note).font(.footnote).foregroundStyle(PL.inkSoft)
                }
                if let proxy = input.metric.proxyNote {
                    Text(proxy).font(.footnote).foregroundStyle(PL.inkSoft)
                }
            }
            .accessibilityElement(children: .combine)

            if !recap.secondary.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(recap.secondary.enumerated()), id: \.offset) { _, c in
                        Rule()
                        ComparisonRow(comparison: c)
                    }
                    Rule()
                }
                .padding(.top, 4)
            }
        }
    }

    private var baselineNote: String {
        let n = input.baselineCount
        guard n > 0 else { return "No earlier posts with this number yet." }
        var s = "Your usual is the median of your last \(n) post\(n == 1 ? "" : "s"), not counting this one."
        if input.comparableSnapshotCount < n {
            s += " \(n - input.comparableSnapshotCount) were recorded at a different age, so read it as rough."
        }
        return s
    }

    // MARK: Compared with your best

    private var bestSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Compared with your best")
            if let best = recap.best {
                let maxV = max(best.value, best.current, 0.0001)
                VStack(alignment: .leading, spacing: 12) {
                    BarLine(label: "This post", value: best.current, max: maxV, text: Fmt.value(best.current, for: best.metric), highlight: true)
                    BarLine(label: best.post.title, value: best.value, max: maxV, text: Fmt.value(best.value, for: best.metric), highlight: false)
                }
                Text(best.isNewBest ? "This is your new best on this measure."
                     : "\(Fmt.percent(best.value > 0 ? best.current / best.value : 0)) of your best. Best posts show what's possible, not what's expected.")
                    .font(.body)
                Text("Best means \(best.metric.bestMeaning).").font(.footnote).foregroundStyle(PL.inkSoft)
            } else {
                Text("No earlier post to compare with yet. This one sets the bar.").font(.body).foregroundStyle(PL.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: What the numbers suggest

    private var suggestSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: "What the numbers suggest")
            ForEach(Array(recap.insights.enumerated()), id: \.offset) { i, text in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text("\(i + 1)")
                        .font(.display(.title3))
                        .foregroundStyle(SceneStyle.forOutcome(outcome).mark)
                        .frame(width: 18, alignment: .leading)
                        .accessibilityHidden(true)
                    Text(text).font(.body).fixedSize(horizontal: false, vertical: true)
                }
            }
            Text("These are possibilities drawn from your own numbers. No one outside TikTok can see exactly why a post was shown to more or fewer people.")
                .font(.footnote).foregroundStyle(PL.inkSoft)
        }
    }

    // MARK: Your next move

    @ViewBuilder private var nextMoveSection: some View {
        if let quest = recap.quest {
            let t = QuestLibrary.template(quest.templateID)
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Your next move", trailing: quest.evidence == .learning ? "An experiment" : nil)
                Button { model.sheet = .quest(quest.id) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(t.title).font(.display(.title2)).multilineTextAlignment(.leading)
                        Text(t.action).font(.body).multilineTextAlignment(.leading)
                        Text(quest.motivation).font(.subheadline).foregroundStyle(PL.ink.opacity(0.7)).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack {
                            questStatus(quest)
                            Spacer()
                            LinkLabel(title: "See an example")
                        }
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundStyle(PL.ink)
                    .background(TicketShape().fill(PL.lime))
                }
                .buttonStyle(PressableStyle())
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func questStatus(_ q: Quest) -> some View {
        switch q.status {
        case .accepted: Label("Your active quest", systemImage: "checkmark").font(.subheadline.weight(.semibold))
        case .attempted: Label("Tried", systemImage: "checkmark").font(.subheadline.weight(.semibold))
        default: EmptyView()
        }
    }

    /// The one primary action on this screen, pinned while the quest is waiting to be accepted.
    @ViewBuilder private var acceptBar: some View {
        if let quest = recap.quest, quest.status == .suggested || quest.status == .replaced {
            let replacing = model.data.activeQuest.map { QuestLibrary.template($0.templateID).title }
            VStack(spacing: 6) {
                Button("Accept quest") {
                    withAnimation(.snappy) { model.acceptQuest(quest.id) }
                    acceptedTick.toggle()
                }
                .buttonStyle(.plInk)
                if let replacing {
                    Text("Replaces “\(replacing)”").font(.footnote).foregroundStyle(PL.inkSoft)
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(PL.paper.overlay(alignment: .top) { Rule() })
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Quest check-in

    private func checkInSection(_ c: RecapPresentation.CheckIn) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Quest check-in")
            Text(c.tried ? "You tried “\(QuestLibrary.template(c.quest.templateID).title)” here. That effort counts, whatever the numbers say."
                 : "You skipped “\(QuestLibrary.template(c.quest.templateID).title)” this time. It's still there when you're ready.")
                .font(.body)
            if c.tried, let before = c.before, let after = c.after {
                let maxV = max(before, after, 0.0001)
                BarLine(label: "This post", value: after, max: maxV, text: Fmt.value(after, for: c.metric), highlight: true)
                BarLine(label: c.sourcePost.title, value: before, max: maxV, text: Fmt.value(before, for: c.metric), highlight: false)
                Text("\(c.metric.title). One post can't prove the quest caused the change, but it's worth noticing.")
                    .font(.footnote).foregroundStyle(PL.inkSoft)
            } else if c.tried {
                Text("\(c.metric.title) wasn't entered on both posts, so there's nothing to compare yet.")
                    .font(.footnote).foregroundStyle(PL.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Details

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rule()
            DisclosureGroup { allNumbers.padding(.vertical, 10) } label: { disclosureLabel("All numbers") }
            Rule()
            if recap.chart.count > 1 {
                DisclosureGroup { chart.padding(.vertical, 10) } label: { disclosureLabel("This post against your recent posts") }
                Rule()
            }
            DisclosureGroup { method.padding(.vertical, 10) } label: { disclosureLabel("How Postlore decided") }
            Rule()
        }
        .tint(PL.ink)
    }

    private func disclosureLabel(_ s: String) -> some View {
        Text(s).font(.body.weight(.semibold)).foregroundStyle(PL.ink).frame(minHeight: 48)
    }

    private var allNumbers: some View {
        let snap = recap.post.snapshots.first { $0.id == recap.record.snapshotID } ?? recap.post.latestSnapshot
        let m = snap?.metrics
        let rows: [(String, String?)] = [
            ("Views", m.map { Fmt.count($0.views) }),
            ("Likes", m?.likes.map { Fmt.count($0) }),
            ("Comments", m?.comments.map { Fmt.count($0) }),
            ("Shares", m?.shares.map { Fmt.count($0) }),
            ("Saves", m?.saves.map { Fmt.count($0) }),
            ("Average watch time", m?.averageWatchSeconds.map { Fmt.seconds($0) }),
            ("Watched to the end", m?.completionRate.map { Fmt.percent($0, digits: 1) }),
            ("Followers gained", m?.followersGained.map { Fmt.count($0) }),
            ("Link clicks", m?.linkClicks.map { Fmt.count($0) }),
            ("Attributed sales", m?.attributedSales.map { Fmt.count($0) }),
            ("Video length", Fmt.seconds(Double(recap.post.durationSeconds))),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(rows, id: \.0) { row in
                HStack {
                    Text(row.0).font(.subheadline)
                    Spacer()
                    Text(row.1 ?? "Not entered")
                        .font(.subheadline.weight(row.1 == nil ? .regular : .semibold))
                        .foregroundStyle(row.1 == nil ? PL.inkFaint : PL.ink)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            if let snap {
                Text("Recorded \(Fmt.dayTime(snap.recordedAt, tz: model.profile.schedule.timeZone)), about \(Int(input.snapshotAgeHours.rounded())) hours after posting. \(snap.source.label).")
                    .font(.footnote).foregroundStyle(PL.inkSoft).padding(.top, 4)
            }
        }
    }

    private var chart: some View {
        let points = recap.chart
        let mark = SceneStyle.forOutcome(outcome).mark
        let summary: String = {
            guard let base = input.baselineValue else { return "Chart of \(input.metric.title)." }
            return "Bar chart of \(input.metric.title) across \(points.count) posts. This post \(Fmt.value(input.currentValue, for: input.metric)), usual \(Fmt.value(base, for: input.metric))."
        }()
        return Chart {
            ForEach(points) { p in
                BarMark(x: .value("Post", p.date, unit: .day), y: .value(input.metric.shortTitle, p.value), width: .ratio(0.6))
                    .foregroundStyle(p.isCurrent ? mark : PL.sunken)
                    .cornerRadius(3)
            }
            if let base = input.baselineValue {
                RuleMark(y: .value("Usual", base))
                    .foregroundStyle(PL.inkSoft)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .leading) { Text("Your usual").font(.caption2).foregroundStyle(PL.inkSoft) }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis { AxisMarks(position: .leading) { _ in AxisValueLabel().font(.caption2) } }
        .frame(height: 170)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private var method: some View {
        let t = recap.record.thresholds
        return VStack(alignment: .leading, spacing: 10) {
            Text("Measure: \(input.metric.title.lowercased()), chosen from your goal to \(model.profile.goal.title.lowercased()).")
            Text("Your usual is the median of up to 10 earlier posts. A post is never part of its own baseline, and Lore States start once 5 earlier posts exist.")
            Text("Under \(Fmt.multiplier(t.orbitFloor)) your usual is Eclipse, up to \(Fmt.multiplier(t.galaxyFloor)) is Orbit, up to \(Fmt.multiplier(t.supernovaFloor)) is Galaxy, and beyond that is Supernova. These are Postlore's defaults, not industry standards.")
            Text("Saved \(Fmt.dayTime(recap.record.computedAt, tz: model.profile.schedule.timeZone)) with its inputs, so this recap won't change unless you update it.")
        }
        .font(.subheadline)
        .foregroundStyle(PL.inkSoft)
    }
}

// MARK: - Pieces

struct ComparisonRow: View {
    let comparison: MetricComparison

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(comparison.metric.title).font(.subheadline.weight(.medium))
                Text("Usual \(comparison.baseline.map { Fmt.value($0, for: comparison.metric) } ?? "—")")
                    .font(.footnote).foregroundStyle(PL.inkSoft)
            }
            Spacer()
            Text(Fmt.value(comparison.current, for: comparison.metric))
                .font(.display(.title3))
                .monospacedDigit()
            if let change = Fmt.change(comparison) {
                Text(change)
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(PL.inkSoft)
                    .frame(minWidth: 56, alignment: .trailing)
            }
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

struct BarLine: View {
    let label: String
    let value: Double
    let max: Double
    let text: String
    let highlight: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.subheadline).lineLimit(1)
                Spacer()
                Text(text).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(PL.sunken)
                    Capsule().fill(highlight ? PL.ink : PL.inkFaint)
                        .frame(width: geo.size.width * CGFloat(Swift.max(0.02, Swift.min(1, value / max))))
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(text)")
    }
}

#Preview("Eclipse recap") {
    let m = AppModel.preview(.fullJourney)
    let id = m.data.postsByDate.last?.id ?? UUID()
    return NavigationStack { PostDetailView(postID: id) }.environment(m)
}

#Preview("Supernova recap") {
    let m = AppModel.preview(.fullJourney)
    let id = m.data.posts.first { $0.recap?.outcome.loreState == .supernova }?.id ?? UUID()
    return NavigationStack { PostDetailView(postID: id) }.environment(m)
}

#Preview("Learning") {
    let m = AppModel.preview(.newCreator)
    let id = m.data.postsByDate.first?.id ?? UUID()
    return NavigationStack { PostDetailView(postID: id) }.environment(m)
}
