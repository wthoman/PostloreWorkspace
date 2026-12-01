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
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                Spacer()
                Text(editing == nil ? "Log a post" : "Update post").font(.display(.headline))
                Spacer()
                Button("Save") { save() }.buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 18)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        IconSquare(symbol: model.isDemo ? "sparkles" : "lock.fill", tone: model.isDemo ? .lavender : .lime, size: 36)
                        Text(model.isDemo ? "Demo mode: this post joins the sample journey only." : "Entered by you, kept on this device.")
                            .font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                    }

                    if !errors.isEmpty {
                        Panel(tone: .pink) {
                            ForEach(errors, id: \.self) { e in Text(e).font(.label(.subheadline)) }
                        }
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                    }

                    Panel {
                        Text("The post").font(.display(.title3))
                        ChunkyField(label: "Title", placeholder: "Thrift flip: $3 corset top", text: $title)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Published").font(.label(.subheadline))
                            DatePicker("Published", selection: $publishedAt, in: ...model.now.addingTimeInterval(3600))
                                .labelsHidden()
                                .tint(PL.violet)
                        }
                        ChunkyField(label: "Video length", placeholder: "0:34", text: $duration, keyboard: .numbersAndPunctuation)
                    }

                    Panel(tone: .lime) {
                        Text("Views").font(.display(.title3))
                        ChunkyField(label: "From TikTok Studio", placeholder: "12.3K", text: $views, keyboard: .numbersAndPunctuation,
                                    hint: "12.3K or 1,204 both work. Leave anything you don't have blank.")
                    }

                    expander("More numbers", "Likes, saves, watch time, followers", "chart.bar.fill", .lavender, isOpen: $showMore) {
                        HStack(spacing: 10) {
                            ChunkyField(label: "Likes", placeholder: "–", text: $likes, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Comments", placeholder: "–", text: $comments, keyboard: .numbersAndPunctuation)
                        }
                        HStack(spacing: 10) {
                            ChunkyField(label: "Shares", placeholder: "–", text: $shares, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Saves", placeholder: "–", text: $saves, keyboard: .numbersAndPunctuation)
                        }
                        HStack(spacing: 10) {
                            ChunkyField(label: "Avg. watch", placeholder: "0:09", text: $avgWatch, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Watched all", placeholder: "%", text: $completion, keyboard: .decimalPad)
                        }
                        ChunkyField(label: "Followers gained", placeholder: "–", text: $followers, keyboard: .numbersAndPunctuation)
                    }

                    expander("Clicks and sales", "Only if you have them", "cart.fill", .sky, isOpen: $showSales) {
                        HStack(spacing: 10) {
                            ChunkyField(label: "Link clicks", placeholder: "–", text: $clicks, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Sales", placeholder: "–", text: $sales, keyboard: .numbersAndPunctuation)
                        }
                    }

                    Panel {
                        ChunkyField(label: "TikTok link (optional)", placeholder: "tiktok.com/@you/video/…", text: $url, keyboard: .URL,
                                    hint: "Saved for your reference. Postlore doesn't read anything from it.")
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    if let quest = askableQuest {
                        Panel(tone: .sun) {
                            Text("Did you try your quest?").font(.display(.title3))
                            Text("“\(QuestLibrary.template(quest.templateID).title)”").font(.label(.subheadline))
                            HStack(spacing: 8) {
                                ChoiceChip(title: "Yes, I tried it", selected: questTried == true, tone: .lime) { questTried = true }
                                ChoiceChip(title: "Not this time", selected: questTried == false, tone: .white) { questTried = false }
                            }
                            Text("Trying earns Fuel whatever the results.").font(.copy(.footnote))
                        }
                    }

                    if editing != nil, existing?.latestSnapshot != nil {
                        Text("Changing the numbers saves a new snapshot with today's date, so the recap can say what changed.")
                            .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear(perform: load)
    }

    private func expander<C: View>(_ title: String, _ subtitle: String, _ symbol: String, _ tone: Tone, isOpen: Binding<Bool>, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { isOpen.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 12) {
                    IconSquare(symbol: symbol, tone: tone, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.label(.body))
                        Text(subtitle).font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                    Spacer()
                    Text(isOpen.wrappedValue ? "Hide" : "Add").font(.label(.footnote)).foregroundStyle(PL.violet)
                }
                .foregroundStyle(PL.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen.wrappedValue { content().transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(14)
        .chunk(.white, radius: 24)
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

#Preview {
    PostEditorView(editing: nil).environment(AppModel.preview(.fullJourney))
}
