import SwiftUI

/// Routes confirmed OCR drafts through the existing validated post editor.
struct PostImportFlowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private enum Route {
        case menu
        case chooseExisting
        case importExisting(UUID)
        case editor(UUID?, PostloreImportDraft?)
    }

    @State private var route: Route = .menu

    var body: some View {
        switch route {
        case .menu:
            ScreenshotImportView(
                onConfirm: { draft in route = .editor(nil, draft) },
                onUpdateExistingPost: { route = .chooseExisting },
                onManualEntry: { route = .editor(nil, nil) }
            )
        case .chooseExisting:
            existingPicker
        case .importExisting(let id):
            if let post = model.data.post(id) {
                ScreenshotImportView(
                    onConfirm: { draft in route = .editor(id, draft) },
                    existingPostTitle: post.title,
                    onBack: { route = .chooseExisting }
                )
            } else {
                Button("Back") { route = .chooseExisting }
            }
        case .editor(let id, let draft):
            PostEditorView(editing: id, importedDraft: draft)
        }
    }

    private var existingPicker: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Button("Back") { route = .menu }
                    Spacer()
                    Image("PostloreLogo")
                        .resizable().scaledToFit().frame(width: 140, height: 48)
                    Spacer()
                    Button("Close") { dismiss() }
                }
                Text("UPDATE YOUR LORE.")
                    .font(.system(size: 32, weight: .black)).italic()
                Text(model.isDemo ? "Choose a sample post." : "Choose the video these screenshots belong to.")
                    .font(.subheadline).foregroundStyle(.secondary)
                if model.data.posts.isEmpty {
                    Text("No posts yet. Import your first post instead.")
                    Button("Import a new post") { route = .menu }
                }
                ForEach(model.data.postsByDate.reversed()) { post in
                    Button { route = .importExisting(post.id) } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(post.title).font(.headline)
                                Text(post.publishedAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        .padding(16)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
        }
        .foregroundStyle(.black)
        .background(Color(red: 0.98, green: 0.98, blue: 0.97))
    }
}
