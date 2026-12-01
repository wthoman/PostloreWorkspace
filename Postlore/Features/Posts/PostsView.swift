import SwiftUI

struct PostsView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingDelete: Post?

    var body: some View {
        let posts = model.data.posts.sorted { $0.publishedAt > $1.publishedAt }
        List {
            Section {
                VStack(alignment: .leading, spacing: 18) {
                    AppHeader()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Posts").font(.display(.largeTitle))
                        Text(model.isDemo ? "Sample history. Your own posts are kept separately." : "Entered by you and kept on this device.")
                            .font(.subheadline).foregroundStyle(PL.inkSoft)
                    }
                }
                .padding(.bottom, 10)
                .listRowInsets(EdgeInsets(top: 0, leading: Space.margin, bottom: 0, trailing: Space.margin))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if posts.isEmpty {
                EmptyStateView(title: "Nothing logged yet",
                               message: "Log a post you've published. Its recap opens 24 hours after it went live.",
                               actionTitle: "Log a post") { model.sheet = .addPost }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(posts) { post in
                    Button { model.postsPath.append(post.id) } label: { PostRow(post: post) }
                        .buttonStyle(PressableStyle())
                        .listRowInsets(EdgeInsets(top: 0, leading: Space.margin, bottom: 0, trailing: Space.margin))
                        .listRowBackground(Color.clear)
                        .listRowSeparatorTint(PL.hairline)
                        .alignmentGuide(.listRowSeparatorLeading) { _ in 68 }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { pendingDelete = post } label: { Label("Delete", systemImage: "trash") }
                            Button { model.sheet = .editPost(post.id) } label: { Label("Update", systemImage: "square.and.pencil") }
                                .tint(PL.ink)
                        }
                        .contextMenu {
                            Button { model.sheet = .editPost(post.id) } label: { Label("Update numbers", systemImage: "square.and.pencil") }
                            Button(role: .destructive) { pendingDelete = post } label: { Label("Delete post", systemImage: "trash") }
                        }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(PL.paper.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("Delete this post?", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                            titleVisibility: .visible, presenting: pendingDelete) { post in
            Button("Delete “\(post.title)”", role: .destructive) { model.deletePost(post.id) }
        } message: { _ in
            Text("Its numbers and recap will be removed. Fuel you've earned stays.")
        }
    }
}

struct PostRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let post: Post

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    PostThumb(post: post, size: 54)
                    details
                    views
                }
            } else {
                HStack(alignment: .center, spacing: 14) {
                    PostThumb(post: post, size: 54)
                    details
                    Spacer(minLength: 8)
                    views.multilineTextAlignment(.trailing)
                }
            }
        }
        .padding(.vertical, 12)
        .foregroundStyle(PL.ink)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(post.recap == nil ? "Shows when the recap opens" : "Opens the recap")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(post.title).font(.body.weight(.semibold)).lineLimit(3).multilineTextAlignment(.leading)
            OutcomePill(outcome: post.recap?.outcome, pendingLabel: pendingLabel)
            let notes = [model.data.attempt(forPost: post.id)?.tried == true ? "Quest tried" : nil,
                         post.recapIsOutdated ? "New numbers" : nil,
                         Fmt.day(post.publishedAt, tz: model.profile.schedule.timeZone)].compactMap { $0 }
            Text(notes.joined(separator: " · ")).font(.footnote).foregroundStyle(PL.inkSoft)
        }
    }

    @ViewBuilder private var views: some View {
        if let m = post.latestMetrics {
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                Text(Fmt.count(m.views)).font(.display(.headline)).monospacedDigit()
                Text("views").font(.caption).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private var pendingLabel: String {
        "Recap \(Fmt.relative(Analytics.recapAvailableAt(post, config: model.config), now: model.now))"
    }
}

#Preview {
    NavigationStack { PostsView() }.environment(AppModel.preview(.fullJourney))
}
