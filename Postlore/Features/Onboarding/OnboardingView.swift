import SwiftUI

/// Setup: one decision per step, sensible defaults, no account needed.
struct OnboardingView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var step = 0
    @State private var profile = CreatorProfile()

    private let lastStep = 6

    var body: some View {
        VStack(spacing: 0) {
            if step > 0 && step < lastStep {
                HStack(spacing: 12) {
                    BackPill { go(step - 1) }
                    SegmentedProgress(filled: step, total: lastStep - 1, height: 18)
                    Button("Skip") { go(lastStep) }
                        .font(.label(.subheadline))
                        .foregroundStyle(PL.violet)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityHint("Keeps the defaults. You can change them later.")
                }
                .padding(.horizontal, Space.margin)
                .padding(.top, 6)
            }

            ScrollView {
                Group {
                    switch step {
                    case 0: welcome
                    case 1: goalStep
                    case 2: nicheStep
                    case 3: formatStep
                    case 4: scheduleStep
                    case 5: avatarStep
                    default: finish
                    }
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .id(step)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(x: 40).combined(with: .opacity), removal: .opacity))
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)

            if step > 0 && step < lastStep {
                Button(step == lastStep - 1 ? "Done" : "Continue") { go(step + 1) }
                    .buttonStyle(.plLime)
                    .padding(.horizontal, Space.margin)
                    .padding(.vertical, 10)
            }
        }
        .background(StarCanvas())
        .sensoryFeedback(.selection, trigger: step)
    }

    private func go(_ s: Int) {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.4, bounce: 0.25)) { step = max(0, min(lastStep, s)) }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Wordmark(style: .title).padding(.top, 10)
            ZStack {
                MascotBackdrop()
                AvatarView(config: profile.avatar, mood: .happy).padding(.horizontal, 60).offset(y: 18)
                Sparkle().fill(PL.sun).frame(width: 26, height: 26).offset(x: 130, y: -110)
                Sparkle().fill(PL.sky).frame(width: 18, height: 18).offset(x: -140, y: 60)
            }
            .frame(height: 320)
            Text("Every post teaches you something.").font(.display(.largeTitle))
            Text("Log a post, read a plain-language recap, and get one thing to try next. Good posts and quiet ones both count.")
                .font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85))
            Button("Get started") { go(1) }.buttonStyle(.plLime).padding(.top, 4)
            Text("About a minute. No account and no TikTok login.")
                .font(.label(.footnote)).foregroundStyle(PL.inkSoft).frame(maxWidth: .infinity)
        }
    }

    private var goalStep: some View {
        StepScaffold(title: "What are you building toward?", note: "Your recaps lead with the numbers that matter for this.") {
            VStack(spacing: 10) {
                ForEach(Array(CreatorGoal.allCases.enumerated()), id: \.element) { i, goal in
                    ChoiceCard(title: goal.title, subtitle: goal.blurb, symbol: goal.symbol, selected: profile.goal == goal, tone: Tone.cycle[i % 5]) { profile.goal = goal }
                }
            }
        }
    }

    private var nicheStep: some View {
        StepScaffold(title: "What do you make?", note: "Used for examples in your quests. It doesn't change how TikTok shows your posts.") {
            VStack(alignment: .leading, spacing: 14) {
                FlowLayout(spacing: 8) {
                    ForEach(ContentNiche.allCases) { n in
                        ChoiceChip(title: n.title, symbol: n.symbol, selected: profile.niche == n, tone: .pink) { profile.niche = n }
                    }
                }
                if profile.niche == .other {
                    ChunkyField(label: "In a few words", placeholder: "Plant care, sneakers, chess…", text: $profile.customNiche)
                }
            }
        }
    }

    private var formatStep: some View {
        StepScaffold(title: "How do you usually film?", note: "Quest examples will match your format.") {
            VStack(spacing: 10) {
                ForEach(Array(ContentFormat.allCases.enumerated()), id: \.element) { i, f in
                    ChoiceCard(title: f.title, symbol: f.symbol, selected: profile.format == f, tone: Tone.cycle[(i + 2) % 5]) { profile.format = f }
                }
            }
        }
    }

    private var scheduleStep: some View {
        StepScaffold(title: "Pick a pace you can keep.", note: "Fuel rewards posting on your own schedule. Change or pause it anytime.") {
            ScheduleEditor(schedule: $profile.schedule)
        }
    }

    private var avatarStep: some View {
        StepScaffold(title: "Meet your co-pilot.", note: "It reacts to every recap. More gear unlocks as you earn Fuel.") {
            AvatarPicker(avatar: $profile.avatar, unlockedFuel: 0)
        }
    }

    private var finish: some View {
        VStack(alignment: .leading, spacing: 18) {
            SceneFrame(outcome: .state(.galaxy)) {
                AvatarScene(avatar: profile.avatar, outcome: .state(.galaxy), characterHeight: 0.6).frame(height: 300)
            }
            Text("You're set.").font(.display(.largeTitle))
            Text("\(profile.goal.title), \(profile.nicheLabel.lowercased()), \(profile.schedule.postsPerWeek) post\(profile.schedule.postsPerWeek == 1 ? "" : "s") a week.")
                .font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85))
            Button("Log my first post") { model.completeOnboarding(profile: profile, startWithDemo: false) }.buttonStyle(.plLime)
            Button("Explore a sample journey first") { model.completeOnboarding(profile: profile, startWithDemo: true) }.buttonStyle(.plQuiet)
            Text("The sample journey uses made-up numbers and is kept apart from your own posts.")
                .font(.label(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }
}

struct StepScaffold<Content: View>: View {
    let title: String
    let note: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.display(.largeTitle)).fixedSize(horizontal: false, vertical: true)
            Text(note).font(.copy(.body)).foregroundStyle(PL.inkSoft)
            content.padding(.top, 14)
        }
        .padding(.top, 10)
    }
}

/// Weekly target and preferred days. Shared by onboarding.
struct ScheduleEditor: View {
    @Binding var schedule: PostingSchedule

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Panel {
                ChunkyStepper(value: $schedule.postsPerWeek, range: 1...14, unit: { $0 == 1 ? "post a week" : "posts a week" })
                    .frame(maxWidth: .infinity)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Days that usually work").font(.label(.body))
                FlowLayout(spacing: 6) {
                    ForEach(Weekday.displayOrder) { day in
                        ChoiceChip(title: day.short, selected: schedule.preferredDays.contains(day), tone: .lime) {
                            if schedule.preferredDays.contains(day) { schedule.preferredDays.remove(day) } else { schedule.preferredDays.insert(day) }
                        }
                    }
                }
                Text("Only used for optional reminders. Posting any day counts.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
    }
}

/// Color and gear picker. Locked gear shows the Fuel it takes.
struct AvatarPicker: View {
    @Binding var avatar: AvatarConfiguration
    let unlockedFuel: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            SceneFrame(outcome: .state(.orbit)) {
                AvatarScene(avatar: avatar, outcome: .state(.orbit), characterHeight: 0.66).frame(height: 230)
            }
            .animation(.spring(duration: 0.35, bounce: 0.3), value: avatar)

            VStack(alignment: .leading, spacing: 10) {
                Text("Color").font(.label(.body))
                HStack(spacing: 10) {
                    ForEach(AvatarColor.allCases) { c in
                        let p = CharacterPalette.forColor(c)
                        let on = avatar.color == c
                        Button { avatar.color = c } label: {
                            ZStack {
                                if on { Sparkle().fill(.white).frame(width: 16, height: 16) }
                            }
                            .frame(width: 48, height: 44)
                        }
                        .buttonStyle(ChunkPress(tone: Tone(fill: p.base, rim: on ? PL.ink : p.shade, text: .white), radius: 24, lip: on ? 5 : 3))
                        .accessibilityLabel(c.title)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Gear").font(.label(.body))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 12) {
                    ForEach(AvatarAccessory.allCases) { acc in
                        let locked = acc.unlockFuel > unlockedFuel
                        let selected = avatar.accessory == acc
                        Button { if !locked { avatar.accessory = acc } } label: {
                            VStack(spacing: 4) {
                                AvatarView(config: .init(color: avatar.color, accessory: acc), mood: .steady, animated: false)
                                    .frame(height: 64)
                                    .saturation(locked ? 0 : 1)
                                    .opacity(locked ? 0.45 : 1)
                                Text(acc.title).font(.label(.footnote)).lineLimit(1).minimumScaleFactor(0.8)
                                Text(locked ? "\(acc.unlockFuel) Fuel" : " ").font(.label(.caption2)).foregroundStyle(PL.inkSoft)
                            }
                            .foregroundStyle(PL.ink)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(ChunkPress(tone: selected ? .lime : .white, radius: 20))
                        .disabled(locked)
                        .accessibilityLabel(locked ? "\(acc.title), locked until \(acc.unlockFuel) Fuel" : acc.title)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
    }
}

#Preview {
    OnboardingView().environment(AppModel.preview(nil, onboarded: false))
}
