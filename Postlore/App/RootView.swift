import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.settings.hasOnboarded {
                MainTabs()
            } else {
                OnboardingView()
            }
        }
        .tint(PL.ink)
        // The palette is designed for light paper; a dark palette hasn't been art-directed yet.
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
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottom) { FuelRewardCard() }
            TabBar()
        }
        .background(PL.paper.ignoresSafeArea())
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .addPost: PostEditorView(editing: nil)
                case .editPost(let id): PostEditorView(editing: id)
                case .settings: SettingsView()
                case .avatar: AvatarEditorView()
                case .quest(let id): QuestDetailView(questID: id).presentationDetents([.large])
                }
            }
            .presentationCornerRadius(28)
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

struct TabBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            item(.home, "Home", "house")
            item(.posts, "Posts", "film.stack")
            Button { model.sheet = .addPost } label: {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(PL.surface)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(PL.ink))
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Log a post")
            item(.journey, "Journey", "point.bottomleft.forward.to.point.topright.scurvepath")
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .background(alignment: .top) {
            PL.paper.overlay(alignment: .top) { Rule() }.ignoresSafeArea()
        }
    }

    private func item(_ tab: AppTab, _ title: String, _ symbol: String) -> some View {
        let selected = model.tab == tab
        return Button {
            if selected {
                switch tab {
                case .home: model.homePath = []
                case .posts: model.postsPath = []
                case .journey: model.journeyPath = []
                }
            }
            model.tab = tab
        } label: {
            VStack(spacing: 3) {
                Image(systemName: selected ? symbol + ".fill" : symbol)
                    .font(.system(size: 19, weight: selected ? .semibold : .regular))
                    .frame(height: 24)
                Text(title).font(.caption2.weight(selected ? .semibold : .regular))
            }
            .foregroundStyle(selected ? PL.ink : PL.inkFaint)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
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
            Button { model.sheet = .settings } label: {
                AvatarView(config: model.profile.avatar, mood: .steady, animated: false)
                    .padding(4)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(PL.sunken))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Profile and settings")
        }
        .frame(minHeight: 44)
    }
}

// MARK: - Fuel reward

/// Rises above the tab bar after a rewarded action, counts up, then settles away.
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
                        .padding(12)
                        .background(Circle().fill(PL.ink.opacity(0.08)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("+\(shown) Fuel")
                            .font(.display(.title2))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(shown)))
                        Text(events.map(\.reason.title).joined(separator: " · "))
                            .font(.footnote)
                            .foregroundStyle(PL.ink.opacity(0.7))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(PL.ink)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(PL.lime))
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                .onTapGesture { withAnimation { model.fuelReward = [] } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Plus \(total) Fuel. \(events.map(\.reason.title).joined(separator: ", ")).")
                .accessibilityAddTraits(.isStaticText)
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
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.45, bounce: 0.18), value: events.isEmpty)
        .sensoryFeedback(.success, trigger: events.isEmpty) { _, new in !new }
    }
}
