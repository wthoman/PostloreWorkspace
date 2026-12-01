import SwiftUI

/// Quick manual entry. Basics first; less common metrics behind "More numbers".
/// Blank fields stay missing. A URL is stored for reference only and fetches nothing.
struct PostEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let editing: UUID?

    @State private var title = ""
    @State private var publishedAt = Date()
    @State private var duration = ""
    @State private var views = ""
    @State private var likes = ""
    @State private var comments = ""
    @State private var shares = ""
    @State private var saves = ""
    @State private var avgWatch = ""
    @State private var completion = ""
    @State private var followers = ""
    @State private var clicks = ""
    @State private var sales = ""
    @State private var url = ""
    @State private var showMore = false
    @State private var showSales = false
    @State private var questTried: Bool?
    @State private var errors: [String] = []
    @State private var loaded = false
    @FocusState private var focused: Bool

    private var existing: Post? { editing.flatMap { model.data.post($0) } }

    /// The active quest can be attempted on a new post published after the quest's source post.
    private var askableQuest: Quest? {
        guard editing == nil, let q = model.data.activeQuest else { return nil }
        if let source = model.data.post(q.sourcePostID), publishedAt <= source.publishedAt { return nil }
        return q
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Label(model.isDemo ? "Demo mode: this post joins the sample journey only." : "Entered by you · stored on this device", systemImage: model.isDemo ? "sparkles" : "lock.fill")
                        .font(.footnote)
                        .foregroundStyle(PL.inkSoft)
                }
                .listRowBackground(Color.clear)

                Section("The post") {
                    TextField("Title or short label", text: $title)
                        .textInputAutocapitalization(.sentences)
                    DatePicker("Published", selection: $publishedAt, in: ...model.now.addingTimeInterval(3600))
                    LabeledField(label: "Video length", placeholder: "0:34", text: $duration, keyboard: .numbersAndPunctuation)
                }

                Section {
                    LabeledField(label: "Views", placeholder: "12.3K", text: $views, keyboard: .numbersAndPunctuation)
                } header: {
                    Text("Numbers")
                } footer: {
                    Text("Use what TikTok Studio shows, like 12.3K or 1,204. Leave anything you don't have blank.")
                }

                Section {
                    DisclosureGroup("More numbers", isExpanded: $showMore) {
                        LabeledField(label: "Likes", placeholder: "Optional", text: $likes, keyboard: .numbersAndPunctuation)
                        LabeledField(label: "Comments", placeholder: "Optional", text: $comments, keyboard: .numbersAndPunctuation)
                        LabeledField(label: "Shares", placeholder: "Optional", text: $shares, keyboard: .numbersAndPunctuation)
                        LabeledField(label: "Saves", placeholder: "Optional", text: $saves, keyboard: .numbersAndPunctuation)
                        LabeledField(label: "Avg. watch time", placeholder: "e.g. 0:09", text: $avgWatch, keyboard: .numbersAndPunctuation)
                        LabeledField(label: "Watched full video", placeholder: "%", text: $completion, keyboard: .decimalPad)
                        LabeledField(label: "Followers gained", placeholder: "Optional", text: $followers, keyboard: .numbersAndPunctuation)
                    }
                    DisclosureGroup("Clicks & sales", isExpanded: $showSales) {
                        LabeledField(label: "Link clicks", placeholder: "Only if you have them", text: $clicks, keyboard: .numbersAndPunctuation)
                        LabeledField(label: "Attributed sales", placeholder: "Only if you have them", text: $sales, keyboard: .numbersAndPunctuation)
                    }
                }

                Section {
                    TextField("https://www.tiktok.com/@you/video/…", text: $url)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("TikTok link (optional)")
                } footer: {
                    Text("Saved for your reference. Postlore doesn't read anything from the link.")
                }

                if let quest = askableQuest {
                    Section {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Did you try your quest?").font(.headline)
                            Text("“\(QuestLibrary.template(quest.templateID).title)”").font(.subheadline).foregroundStyle(PL.inkSoft)
                            HStack(spacing: 8) {
                                ChoiceChip(title: "Yes, I tried it", symbol: "flag.checkered", selected: questTried == true) { questTried = true }
                                ChoiceChip(title: "Not this time", selected: questTried == false) { questTried = false }
                            }
                        }
                        .padding(.vertical, 4)
                    } footer: {
                        Text("Trying earns Fuel whatever the results. Results never take it away.")
                    }
                }

                if editing != nil, existing?.latestSnapshot != nil {
                    Section {
                        Text("Changing the numbers saves a new snapshot with today's date, so the recap can say what changed.")
                            .font(.footnote).foregroundStyle(PL.inkSoft)
                    }
                }

                if !errors.isEmpty {
                    Section {
                        ForEach(errors, id: \.self) { e in
                            Label(e, systemImage: "exclamationmark.circle").foregroundStyle(Color(hex: 0xB3261E))
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(PL.paper.ignoresSafeArea())
            .navigationTitle(editing == nil ? "Add a post" : "Edit post")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() }.fontWeight(.bold) }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { hideKeyboard() }
                }
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        publishedAt = model.now
        guard let p = existing else { return }
        title = p.title
        publishedAt = p.publishedAt
        duration = Fmt.seconds(Double(p.durationSeconds))
        url = p.url ?? ""
        if let m = p.latestMetrics {
            views = "\(m.views)"
            likes = m.likes.map(String.init) ?? ""
            comments = m.comments.map(String.init) ?? ""
            shares = m.shares.map(String.init) ?? ""
            saves = m.saves.map(String.init) ?? ""
            avgWatch = m.averageWatchSeconds.map { Fmt.seconds($0) } ?? ""
            completion = m.completionRate.map { String(format: "%g", ($0 * 1000).rounded() / 10) } ?? ""
            followers = m.followersGained.map(String.init) ?? ""
            clicks = m.linkClicks.map(String.init) ?? ""
            sales = m.attributedSales.map(String.init) ?? ""
            showMore = [likes, comments, shares, saves, avgWatch, completion, followers].contains { !$0.isEmpty }
            showSales = !clicks.isEmpty || !sales.isEmpty
        }
    }

    private func save() {
        var problems: [String] = []
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanTitle.isEmpty { problems.append("Add a title or short label.") }

        func parse<T>(_ f: () throws -> T?) -> T? {
            do { return try f() } catch { problems.append(error.localizedDescription); return nil }
        }
        let dur = parse { try MetricParser.seconds(duration, field: "Video length") }
        if duration.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("Add the video length, like 0:34.") }
        else if let d = dur, d < 1 { problems.append("Video length should be at least 1 second.") }
        let v = parse { try MetricParser.count(views, field: "Views") }
        if views.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("Views is the one number Postlore needs.") }
        let avg = parse { try MetricParser.seconds(avgWatch, field: "Average watch time") }
        if let avg, let dur, avg > dur { problems.append("Average watch time can't be longer than the video.") }

        let metrics = PostMetrics(
            views: v ?? 0,
            likes: parse { try MetricParser.count(likes, field: "Likes") },
            comments: parse { try MetricParser.count(comments, field: "Comments") },
            shares: parse { try MetricParser.count(shares, field: "Shares") },
            saves: parse { try MetricParser.count(saves, field: "Saves") },
            averageWatchSeconds: avg,
            completionRate: parse { try MetricParser.percent(completion, field: "Watched full video") },
            followersGained: parse { try MetricParser.count(followers, field: "Followers gained") },
            linkClicks: parse { try MetricParser.count(clicks, field: "Link clicks") },
            attributedSales: parse { try MetricParser.count(sales, field: "Attributed sales") })

        let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanURL.isEmpty && !URLNormalizer.isValidWebURL(cleanURL) { problems.append("That link doesn't look like a web address.") }
        if publishedAt > model.now.addingTimeInterval(3600) { problems.append("The publish time is in the future.") }
        if askableQuest != nil && questTried == nil { problems.append("Let us know whether you tried your quest.") }

        withAnimation { errors = problems }
        guard problems.isEmpty, let dur else { return }
        let input = PostInput(title: cleanTitle, publishedAt: publishedAt, url: cleanURL.isEmpty ? nil : cleanURL,
                              durationSeconds: Int(dur.rounded()), metrics: metrics)
        if let editing {
            model.updatePost(editing, input: input)
        } else {
            model.addPost(input, questTried: askableQuest == nil ? nil : questTried)
        }
        dismiss()
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

private struct LabeledField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default

    var body: some View {
        HStack {
            Text(label)
            Spacer(minLength: 12)
            TextField(placeholder, text: $text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(maxWidth: 160)
                .accessibilityLabel(label)
        }
    }
}

#Preview {
    PostEditorView(editing: nil).environment(AppModel.preview(.fullJourney))
}
