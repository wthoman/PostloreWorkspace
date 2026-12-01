import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var confirmReset: DemoScenario?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Showing", selection: Binding(get: { model.mode }, set: { model.setMode($0) })) {
                        Text("My posts").tag(DataMode.personal)
                        Text("Demo journey").tag(DataMode.demo)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Data")
                } footer: {
                    Text(model.isDemo
                         ? "You're looking at made-up sample numbers. Your own posts are stored separately and untouched."
                         : "Your posts are entered by you and stored only on this device. Postlore isn't connected to TikTok.")
                }

                Section(model.isDemo ? "Demo profile" : "Your profile") {
                    Picker("Goal", selection: profileBinding(\.goal)) {
                        ForEach(CreatorGoal.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Niche", selection: profileBinding(\.niche)) {
                        ForEach(ContentNiche.allCases) { Text($0.title).tag($0) }
                    }
                    if model.profile.niche == .other {
                        TextField("Describe your niche", text: profileBinding(\.customNiche))
                    }
                    Picker("Format", selection: profileBinding(\.format)) {
                        ForEach(ContentFormat.allCases) { Text($0.title).tag($0) }
                    }
                    Button { model.sheet = .avatar } label: {
                        HStack {
                            Text("Avatar").foregroundStyle(PL.ink)
                            Spacer()
                            AvatarView(config: model.profile.avatar, mood: .steady, animated: false).frame(width: 36)
                        }
                    }
                }

                Section {
                    Stepper("\(model.profile.schedule.postsPerWeek) post\(model.profile.schedule.postsPerWeek == 1 ? "" : "s") a week",
                            value: profileBinding(\.schedule.postsPerWeek), in: 1...14)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Usual posting days").font(.subheadline)
                        FlowLayout(spacing: 6) {
                            ForEach(Weekday.displayOrder) { day in
                                let on = model.profile.schedule.preferredDays.contains(day)
                                ChoiceChip(title: day.short, selected: on) {
                                    model.updateProfile { p in
                                        if on { p.schedule.preferredDays.remove(day) } else { p.schedule.preferredDays.insert(day) }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                    Toggle("Pause my schedule", isOn: profileBinding(\.schedule.isPaused))
                } header: {
                    Text("Posting schedule")
                } footer: {
                    Text("Pausing sets your journey to Docked on purpose. Nothing you've earned goes away. Postlore doesn't claim missed days affect how TikTok treats you.")
                }

                if !model.isDemo {
                    Section {
                        Toggle("Recap reminders", isOn: Binding(get: { model.personal.profile.notifications.recapReminders },
                                                                set: { on in Task { await model.setRecapReminders(on) } }))
                        Toggle("Posting-day reminders", isOn: Binding(get: { model.personal.profile.notifications.scheduleReminders },
                                                                      set: { on in Task { await model.setScheduleReminders(on) } }))
                        if model.personal.profile.notifications.scheduleReminders {
                            Picker("Remind me at", selection: profileBinding(\.schedule.reminderHour)) {
                                ForEach(6..<23) { h in Text(hourLabel(h)).tag(h) }
                            }
                        }
                    } header: {
                        Text("Notifications")
                    } footer: {
                        Text("Recap reminders nudge you 24 hours after a post goes live so you can add fresh numbers and read the recap. They don't mean Postlore fetched anything. Posting-day reminders follow the days above.")
                    }
                }

                Section {
                    NavigationLink("How Postlore reads your numbers") { MethodologyView() }
                }

                Section {
                    ForEach(DemoScenario.allCases) { s in
                        Button("Restart demo: \(s.title)") { confirmReset = s }
                    }
                } header: {
                    Text("Demo")
                } footer: {
                    Text("“Brand-new creator” shows a recap that's still learning your baseline, plus one waiting for its recap.")
                }

                Section {
                    Button("Delete my posts and Fuel", role: .destructive) { confirmDelete = true }
                } footer: {
                    Text("Removes everything you've entered from this device. Your setup choices stay. Demo data isn't affected.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) } }
            .confirmationDialog("Delete your posts and Fuel?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete permanently", role: .destructive) { model.deletePersonalData() }
            } message: {
                Text("This can't be undone.")
            }
            .confirmationDialog("Restart the demo?", isPresented: Binding(get: { confirmReset != nil }, set: { if !$0 { confirmReset = nil } }),
                                titleVisibility: .visible, presenting: confirmReset) { s in
                Button("Restart as “\(s.title)”") {
                    model.resetDemo(s)
                    if !model.isDemo { model.setMode(.demo) }
                    dismiss()
                }
            } message: { _ in
                Text("Sample posts, quests, and Fuel start fresh. Your own posts stay as they are.")
            }
        }
    }

    private func profileBinding<T>(_ keyPath: WritableKeyPath<CreatorProfile, T>) -> Binding<T> {
        Binding(get: { model.profile[keyPath: keyPath] }, set: { v in model.updateProfile { $0[keyPath: keyPath] = v } })
    }

    private func hourLabel(_ h: Int) -> String {
        var c = DateComponents()
        c.hour = h
        let d = Calendar.current.date(from: c) ?? Date()
        return d.formatted(date: .omitted, time: .shortened)
    }
}

struct MethodologyView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                item("Where the numbers come from",
                     "You type them in from TikTok Studio, or you're viewing sample data in the demo. Postlore isn't connected to TikTok and never asks for your TikTok password. A pasted link is stored for reference and fetches nothing.")
                item("Your usual",
                     "Each post is compared with the median of up to 10 of your earlier posts. Never other creators, and never the post itself. Postlore uses the snapshot recorded closest to the same post age, and says so when they differ.")
                item("Lore States",
                     "Eclipse, Orbit, Galaxy, and Supernova come from one measure divided by your usual: under 0.70×, up to 1.25×, up to 2×, and above. These are Postlore's product defaults, not industry standards. With fewer than 5 earlier posts, you'll see “Learning your baseline” instead.")
                item("Which measure",
                     "Followers per 1K views for growing followers. Saves + shares per 1K views for credibility (a stand-in, not proof). Sales or link clicks per 1K views for sales. If those aren't available, views, with a note saying so.")
                item("Recommendations",
                     "Quests come from a small hand-written rules library, using only the numbers you entered. If you only enter views, Postlore won't guess about watch time. Suggestions are possibilities to test, not proof of what caused a result. No one outside TikTok can know exactly why a post was shown to more or fewer people.")
                item("Recap timing",
                     "Recaps open 24 hours after a post goes live. That's Postlore's timing, not a sign the numbers are final. Add a new snapshot anytime and update the recap.")
                item("Privacy",
                     "Everything stays on this device. There's no Postlore account and nothing is sent anywhere.")
            }
            .padding(20)
        }
        .background(PL.paper.ignoresSafeArea())
        .navigationTitle("How it works")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func item(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            DisplayText(title, style: .title3).accessibilityAddTraits(.isHeader)
            Text(body).font(.body)
        }
    }
}

#Preview {
    SettingsView().environment(AppModel.preview(.fullJourney))
}
