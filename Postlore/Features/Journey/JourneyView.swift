import SwiftUI
import Charts

/// Effort (Fuel, pace, quests, comebacks) leads. Performance history comes last and stays small.
struct JourneyView: View {
    @Environment(AppModel.self) private var model
    @State private var showAllFuel = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                AppHeader().padding(.bottom, 14)
                opening
                fuelSection.padding(.top, Space.section)
                paceSection.padding(.top, Space.section)
                questsSection.padding(.top, Space.section)
                comebackSection.padding(.top, Space.section)
                historySection.padding(.top, Space.section)
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(PL.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var opening: some View {
        let status = model.journeyStatus
        return VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .bottomTrailing) {
                AvatarScene(avatar: model.profile.avatar, outcome: model.latestRecapPost?.recap?.outcome, characterHeight: 0.62)
                    .frame(height: 230)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                Button { model.sheet = .avatar } label: {
                    Label("Customize", systemImage: "paintbrush.pointed")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(Capsule().fill(PL.surface))
                        .foregroundStyle(PL.ink)
                }
                .buttonStyle(PressableStyle())
                .padding(12)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Journey").font(.display(.largeTitle))
                Text("\(status.title). \(status.line)").font(.body).foregroundStyle(PL.ink.opacity(0.82))
            }
        }
    }

    // MARK: Fuel

    private var fuelSection: some View {
        let events = model.data.fuelEvents.sorted { $0.createdAt > $1.createdAt }
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: "Fuel")
                FuelBadge(amount: model.data.totalFuel, large: true)
            }
            Text("Earned by showing up, never by views. It never drains.")
                .font(.subheadline).foregroundStyle(PL.inkSoft)
            if events.isEmpty {
                Text("Log a new post to earn your first Fuel.").font(.body)
            } else {
                VStack(spacing: 0) {
                    ForEach(showAllFuel ? events : Array(events.prefix(4))) { e in
                        Rule()
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.reason.title).font(.subheadline.weight(.medium))
                                Text(e.note).font(.footnote).foregroundStyle(PL.inkSoft).lineLimit(1)
                            }
                            Spacer()
                            Text("+\(e.amount)").font(.display(.headline)).monospacedDigit()
                        }
                        .padding(.vertical, 11)
                        .accessibilityElement(children: .combine)
                    }
                    Rule()
                }
                HStack {
                    if events.count > 4 {
                        Button(showAllFuel ? "Show less" : "Show all \(events.count)") { withAnimation(.snappy) { showAllFuel.toggle() } }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    Spacer()
                }
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("+\(FuelRules.postRecorded) for a new post on your schedule, up to your weekly goal.")
                        Text("+\(FuelRules.questAttempted) for trying a quest, whatever the results.")
                        Text("+\(FuelRules.comeback) for posting again after an Eclipse.")
                        Text("Editing or re-adding a post never pays twice. Older posts you import build your baseline without earning Fuel.")
                    }
                    .font(.subheadline).foregroundStyle(PL.inkSoft).padding(.vertical, 6)
                } label: {
                    Text("How Fuel works").font(.subheadline.weight(.semibold)).foregroundStyle(PL.ink)
                }
                .tint(PL.ink)
            }
        }
    }

    // MARK: Pace

    private var paceSection: some View {
        let weeks = JourneyService.weeklyCounts(model.data, now: model.now)
        let target = model.profile.schedule.postsPerWeek
        let met = weeks.filter { $0.count >= target }.count
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Your pace", trailing: "Goal \(target) a week")
            Chart {
                ForEach(weeks) { w in
                    BarMark(x: .value("Week", w.weekStart, unit: .weekOfYear), y: .value("Posts", w.count), width: .ratio(0.55))
                        .foregroundStyle(w.count >= target ? PL.limeDeep : PL.sunken)
                        .cornerRadius(4)
                }
                RuleMark(y: .value("Goal", target))
                    .foregroundStyle(PL.inkSoft)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(.caption2)
                }
            }
            .chartYAxis { AxisMarks(position: .leading) { _ in AxisValueLabel().font(.caption2) } }
            .frame(height: 140)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Posts per week for the last \(weeks.count) weeks. You met your goal of \(target) in \(met) of them. This week, \(weeks.last?.count ?? 0).")
            Text("You met your goal in \(met) of the last \(weeks.count) weeks. Your pace, your call.")
                .font(.subheadline).foregroundStyle(PL.inkSoft)
        }
    }

    // MARK: Quests

    private var questsSection: some View {
        let tried = model.data.attempts.filter(\.tried).sorted { $0.recordedAt > $1.recordedAt }
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Quests you've tried", trailing: tried.isEmpty ? nil : "\(tried.count)")
            if tried.isEmpty {
                Text(model.data.activeQuest == nil ? "Accept a quest from a recap, then try it on your next post." : "Your active quest is waiting for your next post.")
                    .font(.body).foregroundStyle(PL.inkSoft)
            }
            ForEach(tried) { a in
                if let q = model.data.quest(a.questID), let post = model.data.post(a.postID) {
                    Button { model.journeyPath.append(post.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(QuestLibrary.template(q.templateID).title).font(.body.weight(.semibold))
                                Text("Tried on “\(post.title)”").font(.footnote).foregroundStyle(PL.inkSoft)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(PL.inkFaint)
                        }
                        .padding(.vertical, 10)
                        .foregroundStyle(PL.ink)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                }
            }
        }
    }

    // MARK: Comebacks

    private var comebackSection: some View {
        let comebacks = JourneyService.comebacks(model.data, now: model.now)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Comebacks")
            if comebacks.isEmpty {
                Text("When a post lands in Eclipse and you post again anyway, it's recorded here.").font(.body).foregroundStyle(PL.inkSoft)
            }
            ForEach(comebacks) { c in
                HStack(alignment: .top, spacing: 12) {
                    StateGlyph(outcome: .state(.eclipse), size: 18).padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.triedQuest ? "Liftoff. You came back and tried the quest." : "You came back after an Eclipse.")
                            .font(.body.weight(.semibold))
                        Text("“\(c.eclipsePost.title)” to “\(c.returnPost.title)”").font(.footnote).foregroundStyle(PL.inkSoft)
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: History

    private var historySection: some View {
        let posts = model.data.postsByDate
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Lore history")
            if posts.isEmpty {
                Text("Each recap adds a Lore State here.").font(.body).foregroundStyle(PL.inkSoft)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(posts) { p in
                            Button { model.journeyPath.append(p.id) } label: {
                                VStack(spacing: 6) {
                                    PostThumb(post: p, size: 48)
                                    Text(p.recap?.outcome.label ?? "Soon").font(.caption2.weight(.medium)).lineLimit(1)
                                }
                                .frame(width: 58)
                            }
                            .buttonStyle(PressableStyle())
                            .foregroundStyle(PL.ink)
                            .accessibilityLabel("\(p.title), \(p.recap?.outcome.label ?? "recap pending")")
                        }
                    }
                }
                Text("Results move around. That's normal. Fuel is the part you control.")
                    .font(.subheadline).foregroundStyle(PL.inkSoft)
            }
        }
    }
}

struct AvatarEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var avatar = AvatarConfiguration()
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    AvatarPicker(avatar: $avatar, unlockedFuel: model.data.totalFuel)
                    Text("You have \(model.data.totalFuel) Fuel. Unlocks are yours to keep.")
                        .font(.footnote).foregroundStyle(PL.inkSoft)
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 24)
            }
            .background(PL.paper.ignoresSafeArea())
            .navigationTitle("Your co-pilot")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.updateProfile { $0.avatar = avatar }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                avatar = model.profile.avatar
            }
        }
    }
}

#Preview {
    NavigationStack { JourneyView() }.environment(AppModel.preview(.fullJourney))
}
