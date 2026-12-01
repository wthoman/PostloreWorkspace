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
                HStack(spacing: 8) {
                    Button { go(step - 1) } label: {
                        Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    ProgressView(value: Double(step), total: Double(lastStep - 1))
                        .tint(PL.ink)
                        .accessibilityLabel("Step \(step) of \(lastStep - 1)")
                    Button("Skip") { go(lastStep) }
                        .font(.subheadline.weight(.medium))
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityHint("Keeps the defaults. You can change them later in Settings.")
                }
                .padding(.horizontal, 12)
                .foregroundStyle(PL.ink)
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
                .padding(.horizontal, Space.margin)
                .padding(.top, 8)
                .padding(.bottom, 24)
                .id(step)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .offset(x: 24).combined(with: .opacity), removal: .opacity))
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)

            if step > 0 && step < lastStep {
                Button(step == lastStep - 1 ? "Done" : "Continue") { go(step + 1) }
                    .buttonStyle(.plInk)
                    .padding(.horizontal, Space.margin)
                    .padding(.vertical, 10)
            }
        }
        .background(PL.paper.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: step)
    }

    private func go(_ s: Int) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.28)) { step = max(0, min(lastStep, s)) }
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 18) {
            Wordmark().padding(.top, 8)
            AvatarScene(avatar: profile.avatar, outcome: nil, characterHeight: 0.6)
                .frame(height: 330)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            Text("Every post teaches you something.").font(.display(.largeTitle))
            Text("Log a post, read a plain-language recap, and get one thing to try next. Good posts and quiet ones both count.")
                .font(.body).foregroundStyle(PL.ink.opacity(0.82))
            Button("Get started") { go(1) }.buttonStyle(.plInk).padding(.top, 4)
            Text("About a minute. No account and no TikTok login.")
                .font(.footnote).foregroundStyle(PL.inkSoft)
                .frame(maxWidth: .infinity)
        }
    }

    private var goalStep: some View {
        StepScaffold(title: "What are you building toward?", note: "Your recaps will lead with the numbers that matter for this.") {
            VStack(spacing: 10) {
                ForEach(CreatorGoal.allCases) { goal in
                    ChoiceCard(title: goal.title, subtitle: goal.blurb, symbol: goal.symbol, selected: profile.goal == goal) { profile.goal = goal }
                }
            }
        }
    }

    private var nicheStep: some View {
        StepScaffold(title: "What do you make?", note: "Used for examples in your quests. It doesn't change how TikTok shows your posts.") {
            VStack(alignment: .leading, spacing: 14) {
                FlowLayout(spacing: 8) {
                    ForEach(ContentNiche.allCases) { niche in
                        ChoiceChip(title: niche.title, selected: profile.niche == niche) { profile.niche = niche }
                    }
                }
                if profile.niche == .other {
                    TextField("A few words is plenty", text: $profile.customNiche)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PL.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(PL.hairline))
                        .submitLabel(.done)
                }
            }
        }
    }

    private var formatStep: some View {
        StepScaffold(title: "How do you usually film?", note: "Quest examples will match your format.") {
            VStack(spacing: 10) {
                ForEach(ContentFormat.allCases) { f in
                    ChoiceCard(title: f.title, symbol: f.symbol, selected: profile.format == f) { profile.format = f }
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
            AvatarScene(avatar: profile.avatar, outcome: .state(.galaxy), characterHeight: 0.6)
                .frame(height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            Text("You're set.").font(.display(.largeTitle))
            Text("\(profile.goal.title), \(profile.nicheLabel.lowercased()), \(profile.schedule.postsPerWeek) post\(profile.schedule.postsPerWeek == 1 ? "" : "s") a week.")
                .font(.body).foregroundStyle(PL.ink.opacity(0.82))
            VStack(spacing: 10) {
                Button("Log my first post") { model.completeOnboarding(profile: profile, startWithDemo: false) }
                    .buttonStyle(.plInk)
                Button("Explore a sample journey first") { model.completeOnboarding(profile: profile, startWithDemo: true) }
                    .buttonStyle(.plQuiet)
            }
            .padding(.top, 4)
            Text("The sample journey uses made-up numbers and is kept apart from your own posts.")
                .font(.footnote).foregroundStyle(PL.inkSoft)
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
            Text(note).font(.body).foregroundStyle(PL.inkSoft)
            content.padding(.top, 14)
        }
        .padding(.top, 12)
    }
}

/// Weekly target and preferred days. Shared by onboarding and Settings.
struct ScheduleEditor: View {
    @Binding var schedule: PostingSchedule

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(schedule.postsPerWeek)").font(.system(size: 56, weight: .bold, design: .serif)).monospacedDigit()
                        .contentTransition(.numericText(value: Double(schedule.postsPerWeek)))
                    Text(schedule.postsPerWeek == 1 ? "post a week" : "posts a week").font(.body).foregroundStyle(PL.inkSoft)
                }
                Spacer()
                Stepper("Posts per week", value: $schedule.postsPerWeek.animation(.snappy), in: 1...14)
                    .labelsHidden()
                    .accessibilityLabel("Posts per week")
                    .accessibilityValue("\(schedule.postsPerWeek)")
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Days that usually work").font(.body.weight(.semibold))
                FlowLayout(spacing: 6) {
                    ForEach(Weekday.displayOrder) { day in
                        ChoiceChip(title: day.short, selected: schedule.preferredDays.contains(day)) {
                            if schedule.preferredDays.contains(day) { schedule.preferredDays.remove(day) } else { schedule.preferredDays.insert(day) }
                        }
                    }
                }
                Text("Only used for optional reminders. Posting any day counts.")
                    .font(.footnote).foregroundStyle(PL.inkSoft)
            }
        }
    }
}

/// Color and gear picker. Locked gear shows the Fuel needed.
struct AvatarPicker: View {
    @Binding var avatar: AvatarConfiguration
    let unlockedFuel: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            AvatarScene(avatar: avatar, outcome: .state(.orbit), characterHeight: 0.66)
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                .animation(.snappy, value: avatar)

            VStack(alignment: .leading, spacing: 10) {
                Text("Color").font(.body.weight(.semibold))
                HStack(spacing: 12) {
                    ForEach(AvatarColor.allCases) { c in
                        let p = CharacterPalette.forColor(c)
                        Button { avatar.color = c } label: {
                            Circle().fill(p.base)
                                .frame(width: 40, height: 40)
                                .padding(3)
                                .overlay(Circle().strokeBorder(avatar.color == c ? PL.ink : .clear, lineWidth: 2))
                                .frame(width: 46, height: 46)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(c.title)
                        .accessibilityAddTraits(avatar.color == c ? .isSelected : [])
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Gear").font(.body.weight(.semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 10)], spacing: 10) {
                    ForEach(AvatarAccessory.allCases) { acc in
                        let locked = acc.unlockFuel > unlockedFuel
                        let selected = avatar.accessory == acc
                        Button { if !locked { avatar.accessory = acc } } label: {
                            VStack(spacing: 6) {
                                AvatarView(config: .init(color: avatar.color, accessory: acc), mood: .steady, animated: false)
                                    .frame(height: 64)
                                    .saturation(locked ? 0 : 1)
                                    .opacity(locked ? 0.45 : 1)
                                Text(acc.title).font(.footnote.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                                Text(locked ? "\(acc.unlockFuel) Fuel" : " ")
                                    .font(.caption).foregroundStyle(PL.inkSoft)
                            }
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(PL.surface))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? PL.ink : PL.hairline, lineWidth: selected ? 2 : 1))
                        }
                        .buttonStyle(PressableStyle())
                        .foregroundStyle(PL.ink)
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
