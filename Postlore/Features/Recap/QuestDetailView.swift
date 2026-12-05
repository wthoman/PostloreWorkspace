import SwiftUI

struct QuestDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let questID: UUID
    @State private var acceptedTick = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Quest") { dismiss() }
            if let quest = model.data.quest(questID) {
                content(quest)
            } else {
                Spacer()
                EmptyStateView(title: "This quest is gone", message: "The post it came from may have been deleted.")
                Spacer()
            }
        }
        .sensoryFeedback(.success, trigger: acceptedTick)
    }

    private func content(_ quest: Quest) -> some View {
        let t = QuestLibrary.template(quest.templateID)
        let source = model.data.post(quest.sourcePostID)
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        IconSquare(symbol: "flag.checkered", tone: .white, size: 44)
                        Spacer()
                        Text(quest.evidence == .learning ? "Experiment" : "Quest")
                            .font(.system(.caption, design: .rounded, weight: .heavy))
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .chunk(.white, radius: 10, lip: 2)
                    }
                    Text(t.title).font(.display(.largeTitle))
                    Text(t.action).font(.copy(.title3))
                }
                .foregroundStyle(PL.ink)
                .padding(20)
                .chunk(.lime, radius: 28, lip: 6)

                block("For example", "lightbulb.fill", .sun, t.example(for: model.profile.format, niche: model.profile.niche, customNiche: model.profile.customNiche)
                      + (model.personal.profile.audience?.nilIfBlank.map { "\n\nPicture \($0) watching. Would this make them stay?" } ?? ""))
                block("Why this one", "magnifyingglass", .lavender, quest.motivation + (source.map { " From your recap of “\($0.title)”." } ?? ""))
                block("Afterward", "chart.bar.fill", .sky, t.compareAfter + " One post can't prove a change caused a result, but it's a useful signal.")
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 6)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar(quest) }
    }

    @ViewBuilder
    private func actionBar(_ quest: Quest) -> some View {
        let active = model.data.activeQuest
        VStack(spacing: 6) {
            switch quest.status {
            case .accepted:
                Button("I posted it. Add the post") { model.sheet = .addPost }.buttonStyle(.plInk)
                Text("Your active quest. We'll ask about it when you add your next post.")
                    .font(.label(.footnote)).foregroundStyle(PL.inkSoft).multilineTextAlignment(.center)
            case .attempted:
                let post = model.data.attempts.first { $0.questID == quest.id && $0.tried }.flatMap { model.data.post($0.postID) }
                Text("You tried this\(post.map { " on “\($0.title)”" } ?? ""). That counts.")
                    .font(.label(.body)).frame(maxWidth: .infinity, minHeight: 54).chunk(.lime, radius: 18, lip: 4)
            case .suggested, .replaced:
                Button("Accept quest") {
                    withAnimation(.snappy) { model.acceptQuest(quest.id) }
                    acceptedTick.toggle()
                }
                .buttonStyle(.plLime)
                Text(active.map { "Replaces “\(QuestLibrary.template($0.templateID).title)”. One quest at a time." }
                     ?? "Accepting is free. Trying it on a post earns Fuel.")
                    .font(.label(.footnote)).foregroundStyle(PL.inkSoft).multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(PL.ink)
        .padding(.horizontal, Space.margin)
        .padding(.vertical, 10)
        .background(Color.white.overlay(alignment: .top) { Rectangle().fill(PL.whiteLip).frame(height: 2) }.ignoresSafeArea(edges: .bottom))
    }

    private func block(_ title: String, _ symbol: String, _ tone: Tone, _ text: String) -> some View {
        Panel {
            HStack(spacing: 12) {
                IconSquare(symbol: symbol, tone: tone, size: 40)
                Text(title).font(.display(.title3))
            }
            Text(text).font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(PL.ink)
    }
}

#Preview {
    let m = AppModel.preview(.fullJourney)
    let qid = m.data.postsByDate.last?.recap?.questID ?? UUID()
    return QuestDetailView(questID: qid).environment(m)
}
