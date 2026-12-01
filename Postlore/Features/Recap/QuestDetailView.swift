import SwiftUI

struct QuestDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let questID: UUID
    @State private var acceptedTick = false

    var body: some View {
        NavigationStack {
            Group {
                if let quest = model.data.quest(questID) {
                    content(quest)
                } else {
                    EmptyStateView(title: "This quest is gone", message: "The post it came from may have been deleted.")
                }
            }
            .background(PL.paper.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .sensoryFeedback(.success, trigger: acceptedTick)
    }

    private func content(_ quest: Quest) -> some View {
        let t = QuestLibrary.template(quest.templateID)
        let source = model.data.post(quest.sourcePostID)
        return ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(quest.evidence == .learning ? "An experiment for your next post" : "A quest for your next post")
                        .font(.label(.subheadline)).foregroundStyle(PL.ink.opacity(0.7))
                    Text(t.title).font(.display(.largeTitle))
                    Text(t.action).font(.title3)
                }
                .padding(22)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(PL.ink)
                .background(TicketShape().fill(PL.lime))

                block("For example", t.example(for: model.profile.format, niche: model.profile.niche))
                block("Why this one", quest.motivation + (source.map { " From your recap of “\($0.title)”." } ?? ""))
                block("Afterward", t.compareAfter + " One post can't prove a change caused a result, but it's a useful signal.")
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar(quest) }
    }

    @ViewBuilder
    private func actionBar(_ quest: Quest) -> some View {
        let active = model.data.activeQuest
        VStack(spacing: 6) {
            switch quest.status {
            case .accepted:
                Button("I posted. Log it") { model.sheet = .addPost }
                    .buttonStyle(.plInk)
                Text("This is your active quest. We'll ask about it when you log your next post.")
                    .font(.footnote).foregroundStyle(PL.inkSoft).multilineTextAlignment(.center)
            case .attempted:
                let post = model.data.attempts.first { $0.questID == quest.id && $0.tried }.flatMap { model.data.post($0.postID) }
                Text("You tried this\(post.map { " on “\($0.title)”" } ?? ""). That counts.")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 52)
            case .suggested, .replaced:
                Button("Accept quest") {
                    withAnimation(.snappy) { model.acceptQuest(quest.id) }
                    acceptedTick.toggle()
                }
                .buttonStyle(.plInk)
                Text(active.map { "Replaces “\(QuestLibrary.template($0.templateID).title)”. One quest at a time." }
                     ?? "Accepting is free. Trying it on a post earns Fuel.")
                    .font(.footnote).foregroundStyle(PL.inkSoft).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.vertical, 10)
        .background(PL.paper.overlay(alignment: .top) { Rule() })
    }

    private func block(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.display(.title3))
            Text(text).font(.body).foregroundStyle(PL.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    let m = AppModel.preview(.fullJourney)
    let qid = m.data.postsByDate.last?.recap?.questID ?? UUID()
    return QuestDetailView(questID: qid).environment(m)
}
