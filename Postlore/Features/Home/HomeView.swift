import SwiftUI

/// Reading order: what happened → what it means → your next move → how you're progressing.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                AppHeader()
                    .padding(.bottom, 14)
                if model.data.posts.isEmpty {
                    FirstRunStory()
                } else {
                    LatestStory()
                    NextMove()
                        .padding(.top, Space.section)
                    ProgressSection()
                        .padding(.top, Space.section)
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(PL.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Latest story

struct LatestStory: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let post = model.latestRecapPost
        let recap = post.flatMap { model.recap(for: $0.id) }
        let outcome = post?.recap?.outcome
        let liftoff: Bool = { if case .liftoff = model.journeyStatus { true } else { false } }()

        VStack(alignment: .leading, spacing: 16) {
            Button {
                if let post { model.homePath.append(post.id) }
            } label: {
                AvatarScene(avatar: model.profile.avatar, outcome: outcome, characterHeight: 0.6, groundLevel: 0.84,
                            kindOverride: liftoff ? .fresh : nil, moodOverride: liftoff ? .happy : nil)
                    .frame(height: 290)
                    .overlay(alignment: .topLeading) {
                        if liftoff {
                            Label("Liftoff", systemImage: "arrow.up.right")
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().fill(PL.lime))
                                .foregroundStyle(PL.ink)
                                .padding(14)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
            .buttonStyle(PressableStyle())
            .disabled(post == nil)
            .accessibilityLabel(post == nil ? "Your co-pilot" : "Open the recap for \(post?.title ?? "")")

            VStack(alignment: .leading, spacing: 8) {
                if let post {
                    Text("Your latest recap · \(post.title)")
                        .font(.label(.subheadline))
                        .foregroundStyle(PL.inkSoft)
                        .lineLimit(1)
                }
                Text(liftoff ? "Liftoff. You came back." : headline(outcome))
                    .font(.display(.title))
                    .foregroundStyle(PL.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if liftoff {
                    Text("After an Eclipse, you posted again and tried your quest. That's the hard part, and it's done.")
                        .font(.body)
                        .foregroundStyle(PL.ink)
                } else if let recap {
                    Text(summary(recap))
                        .font(.body)
                        .foregroundStyle(PL.ink.opacity(0.82))
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 16) {
                    if let post {
                        Button { model.homePath.append(post.id) } label: { LinkLabel(title: "Read the recap") }
                    }
                    if let pending = model.pendingPost {
                        let at = Analytics.recapAvailableAt(pending, config: model.config)
                        Label("Next recap \(Fmt.relative(at, now: model.now))", systemImage: "clock")
                            .font(.footnote)
                            .foregroundStyle(PL.inkSoft)
                    }
                }
            }
        }
    }

    private func headline(_ outcome: RecapOutcome?) -> String {
        switch outcome {
        case .state(.eclipse): "A quiet one. Your post entered Eclipse."
        case .state(.orbit): "Steady. Your post is in Orbit."
        case .state(.galaxy): "Your post reached Galaxy."
        case .state(.supernova): "Supernova. That one took off."
        case .learningBaseline: "Postlore is learning your usual."
        case .insufficientData: "Not enough data to compare yet."
        case nil: "Your first recap is on its way."
        }
    }

    private func summary(_ r: RecapPresentation) -> String {
        let input = r.input
        let lead: String
        if let ratio = input.ratio {
            lead = "\(Fmt.multiplier(ratio)) your usual \(input.metric.shortTitle)."
        } else if case .learningBaseline(let have, let need) = r.record.outcome {
            lead = "\(have) of \(need) posts logged before Lore States start."
        } else {
            lead = ""
        }
        let insight = r.insights.first.map { " " + $0 } ?? ""
        return (lead + insight).trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - First run

struct FirstRunStory: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            AvatarScene(avatar: model.profile.avatar, outcome: nil, characterHeight: 0.6)
                .frame(height: 290)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            Text("Your next chapter starts here.")
                .font(.display(.title))
            Text("Log a post you've published with the numbers from TikTok Studio. Views is all you need to start. Postlore compares you only with yourself.")
                .font(.body)
                .foregroundStyle(PL.ink.opacity(0.82))
            Button("Log your first post") { model.sheet = .addPost }
                .buttonStyle(.plInk)
                .padding(.top, 4)
            if !model.isDemo {
                Button("Explore a sample journey") { model.setMode(.demo) }
                    .buttonStyle(.plQuiet)
            }
        }
    }
}

// MARK: - Next move

struct TicketShape: Shape {
    func path(in rect: CGRect) -> Path {
        let body = Path(roundedRect: rect, cornerRadius: 24, style: .continuous)
        let notch: CGFloat = 9
        var notches = Path()
        let y = rect.minY + min(rect.height * 0.5, 84)
        notches.addEllipse(in: CGRect(x: rect.minX - notch, y: y - notch, width: notch * 2, height: notch * 2))
        notches.addEllipse(in: CGRect(x: rect.maxX - notch, y: y - notch, width: notch * 2, height: notch * 2))
        return body.subtracting(notches)
    }
}

struct NextMove: View {
    @Environment(AppModel.self) private var model
    @State private var acceptedTick = false

    var body: some View {
        let active = model.data.activeQuest
        let suggested = model.latestRecapPost.flatMap { model.data.quest($0.recap?.questID) }.flatMap { $0.status == .suggested ? $0 : nil }
        if let quest = active ?? suggested {
            let t = QuestLibrary.template(quest.templateID)
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: active != nil ? "Your quest" : "Your next move",
                              trailing: quest.evidence == .learning ? "An experiment" : nil)
                VStack(alignment: .leading, spacing: 14) {
                    Button { model.sheet = .quest(quest.id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t.title).font(.display(.title2)).multilineTextAlignment(.leading)
                            Text(t.action).font(.body).multilineTextAlignment(.leading)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint("Shows why and an example")

                    if active != nil {
                        Text("When you post next, log it here and we'll ask if you tried it.")
                            .font(.subheadline).foregroundStyle(PL.ink.opacity(0.72))
                        Button("I posted. Log it") { model.sheet = .addPost }
                            .buttonStyle(.plInk)
                    } else {
                        HStack(spacing: 10) {
                            Button("Accept quest") {
                                model.acceptQuest(quest.id)
                                acceptedTick.toggle()
                            }
                            .buttonStyle(.plInk)
                            Button("Details") { model.sheet = .quest(quest.id) }
                                .buttonStyle(PLButtonStyle(kind: .quiet, fullWidth: false))
                        }
                    }
                }
                .padding(20)
                .foregroundStyle(PL.ink)
                .background(TicketShape().fill(PL.lime))
            }
            .sensoryFeedback(.success, trigger: acceptedTick)
            .animation(.snappy, value: active?.id)
        }
    }
}

// MARK: - Progress

struct ProgressSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let progress = model.weekProgress
        let status = model.journeyStatus
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "This week")
            HStack(alignment: .center, spacing: 18) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(progress.posted) of \(progress.target) posts")
                        .font(.body.weight(.semibold))
                        .monospacedDigit()
                    SegmentedProgress(filled: progress.posted, total: progress.target)
                }
                .accessibilityElement(children: .combine)
                Button { model.tab = .journey } label: { FuelBadge(amount: model.data.totalFuel, large: true) }
                    .buttonStyle(PressableStyle())
                    .accessibilityHint("Opens your journey")
            }
            Text("\(status.title). \(status.line)")
                .font(.subheadline)
                .foregroundStyle(PL.inkSoft)
        }
    }
}

#Preview("Full journey") {
    NavigationStack { HomeView() }.environment(AppModel.preview(.fullJourney))
}

#Preview("New creator") {
    NavigationStack { HomeView() }.environment(AppModel.preview(.newCreator))
}

#Preview("Empty") {
    NavigationStack { HomeView() }.environment(AppModel.preview(nil))
}
