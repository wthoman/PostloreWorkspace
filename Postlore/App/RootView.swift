import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.settings.hasOnboarded && model.settings.creatorSetupVersion == 1 {
                MainTabs()
            } else {
                OnboardingView()
            }
        }
        .fontDesign(.rounded)
        .tint(PL.violet)
        // The palette is designed for the lilac canvas; a dark variant hasn't been art-directed yet.
        .preferredColorScheme(.light)
        .alert("Something needs attention", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            Group {
                switch model.tab {
                case .home:
                    NavigationStack(path: $model.homePath) { HomeView().postDestinations() }
                case .posts:
                    NavigationStack(path: $model.postsPath) { PostsView().postDestinations() }
                case .journey:
                    NavigationStack(path: $model.journeyPath) { JourneyView().postDestinations() }
                case .you:
                    ProfileView()
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) { FuelRewardCard() }
            TabBar()
        }
        .background(StarCanvas())
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .addPost: PostImportFlowView()
                case .editPost(let id): PostEditorView(editing: id)
                case .settings: ProfileView(asSheet: true)
                case .avatar: AvatarEditorView()
                case .quest(let id): QuestDetailView(questID: id)
                }
            }
            .fontDesign(.rounded)
            .presentationCornerRadius(32)
            .presentationBackground { StarCanvas() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh() }
        }
        .onAppear { model.refresh() }
    }
}

private extension View {
    func postDestinations() -> some View {
        navigationDestination(for: UUID.self) { PostDetailView(postID: $0) }
    }
}

// MARK: - Tab bar

/// Five equal slots: the raised add button is exactly centered.
struct TabBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Home") { HomeGlyph() }
            item(.posts, "Posts") { PostsGlyph() }
            Button { model.sheet = .addPost } label: {
                PlusGlyph().fill(PL.ink).frame(width: 20, height: 20)
                    .frame(width: 56, height: 48)
            }
            .buttonStyle(ChunkPress(tone: .lime, radius: 18, lip: 5))
            .frame(maxWidth: .infinity)
            .offset(y: -6)
            .accessibilityLabel("Log a post")
            item(.journey, "Journey") { JourneyGlyph() }
            item(.you, "You") { YouGlyph() }
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .background(alignment: .top) {
            Color.white
                .overlay(alignment: .top) { Rectangle().fill(PL.whiteLip).frame(height: 2) }
                .ignoresSafeArea()
        }
    }

    private func item<G: Shape>(_ tab: AppTab, _ title: String, glyph: () -> G) -> some View {
        let selected = model.tab == tab
        let g = glyph()
        return Button {
            if selected {
                switch tab {
                case .home: model.homePath = []
                case .posts: model.postsPath = []
                case .journey: model.journeyPath = []
                case .you: break
                }
            }
            withAnimation(.spring(duration: 0.3, bounce: 0.35)) { model.tab = tab }
        } label: {
            VStack(spacing: 3) {
                g.fill(selected ? PL.violet : PL.inkFaint)
                    .frame(width: 24, height: 24)
                    .scaleEffect(selected ? 1.1 : 1)
                Text(title).font(.system(.caption2, design: .rounded, weight: .heavy))
                    .foregroundStyle(selected ? PL.violet : PL.inkFaint)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.lavender)
                        .padding(.horizontal, 6)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

// MARK: - Header

struct AppHeader: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 10) {
            Wordmark()
            if model.isDemo { DemoBadge() }
            Spacer()
            Button { model.tab = .journey } label: { FuelBadge(amount: model.data.totalFuel) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens your journey")
        }
        .frame(minHeight: 44)
    }
}

// MARK: - Fuel reward

struct FuelRewardCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    var body: some View {
        let events = model.fuelReward
        let total = events.reduce(0) { $0 + $1.amount }
        ZStack {
            if !events.isEmpty {
                HStack(alignment: .center, spacing: 14) {
                    BoltMark().frame(width: 22, height: 30)
                        .frame(width: 52, height: 50)
                        .chunk(.white, radius: 16, lip: 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("+\(shown) Fuel")
                            .font(.number(.title2))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(shown)))
                        Text(events.map(\.reason.title).joined(separator: " · "))
                            .font(.label(.footnote))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(PL.ink)
                .padding(14)
                .chunk(.sun, radius: 24, lip: 5)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .scale(scale: 0.9)))
                .onTapGesture { withAnimation { model.fuelReward = [] } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Plus \(total) Fuel. \(events.map(\.reason.title).joined(separator: ", ")).")
                .task(id: events.map(\.id)) {
                    shown = reduceMotion ? total : 0
                    if !reduceMotion {
                        try? await Task.sleep(for: .milliseconds(250))
                        withAnimation(.snappy(duration: 0.6)) { shown = total }
                    }
                    try? await Task.sleep(for: .seconds(3.4))
                    withAnimation(.easeInOut(duration: 0.3)) { model.fuelReward = [] }
                }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.35), value: events.isEmpty)
        .sensoryFeedback(.success, trigger: events.isEmpty) { _, new in !new }
    }
}
