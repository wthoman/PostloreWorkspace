import SwiftUI

struct PostsView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingDelete: Post?

    var body: some View {
        let posts = model.data.posts.sorted { $0.publishedAt > $1.publishedAt }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                AppHeader()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Posts").font(.display(.largeTitle))
                    Text(model.isDemo ? "Sample history. Your own posts are kept separately." : "Entered by you and kept on this device.")
                        .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
                }
                .padding(.bottom, 6)

                if posts.isEmpty {
                    EmptyStateView(title: "Nothing logged yet",
                                   message: "Log a post you've published. Its recap opens 24 hours after it went live.",
                                   actionTitle: "Log a post") { model.sheet = .addPost }
                } else {
                    ForEach(posts) { post in
                        Button { model.postsPath.append(post.id) } label: { PostRow(post: post) }
                            .buttonStyle(ChunkPress(tone: .white, radius: 24))
                            .contextMenu {
                                Button { model.sheet = .editPost(post.id) } label: { Label("Update numbers", systemImage: "square.and.pencil") }
                                Button(role: .destructive) { pendingDelete = post } label: { Label("Delete post", systemImage: "trash") }
                            }
                    }
                }
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
        .chunkyConfirm(Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                       title: "Delete this post?", message: "Its numbers and recap will be removed. Fuel you've earned stays.",
                       confirm: "Delete post") {
            if let p = pendingDelete { model.deletePost(p.id) }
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
                    PostThumb(post: post, size: 56, avatar: model.profile.avatar)
                    details
                    views
                }
            } else {
                HStack(alignment: .center, spacing: 14) {
                    PostThumb(post: post, size: 56, avatar: model.profile.avatar)
                    details
                    Spacer(minLength: 8)
                    views
                }
            }
        }
        .padding(12)
        .foregroundStyle(PL.ink)
        .accessibilityElement(children: .combine)
        .accessibilityHint(post.recap == nil ? "Shows when the recap opens" : "Opens the recap")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(post.title).font(.label(.body)).lineLimit(3).multilineTextAlignment(.leading)
            HStack(spacing: 6) {
                OutcomePill(outcome: post.recap?.outcome, pendingLabel: pendingLabel)
                if model.data.attempt(forPost: post.id)?.tried == true {
                    Text("Quest tried").font(.system(.caption, design: .rounded, weight: .heavy))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .chunk(.lime, radius: 10, lip: 2)
                }
            }
            Text([post.recapIsOutdated ? "New numbers" : nil, Fmt.day(post.publishedAt, tz: model.profile.schedule.timeZone)].compactMap { $0 }.joined(separator: " · "))
                .font(.label(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    @ViewBuilder private var views: some View {
        if let m = post.latestMetrics {
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                Text(Fmt.count(m.views)).font(.number(.title3)).monospacedDigit()
                Text("views").font(.label(.caption)).foregroundStyle(PL.inkSoft)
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
