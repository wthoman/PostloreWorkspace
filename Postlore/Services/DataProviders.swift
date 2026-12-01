import Foundation

/// The boundary between Postlore's rules and where numbers come from.
///
/// Active today:
/// - `DemoDataProvider`: seeded sample history, always labeled as sample data.
/// - Manual entry: the creator types what they see in TikTok Studio (`DataSource.manual`).
///
/// Not implemented: a remote integration. TikTok's Login Kit authenticates a user, but it does
/// not by itself grant private creator analytics, and a pasted URL grants nothing. A future
/// `RemoteAnalyticsProvider` needs an approved developer app, the right scopes, account
/// eligibility checks, and a backend for token exchange (tokens in the Keychain, never hardcoded).
/// It would return `MetricSnapshot`s with `source: .remote` and feed the same engine.
protocol RemoteAnalyticsProvider {
    var isConfigured: Bool { get }
    func fetchSnapshots(for posts: [Post]) async throws -> [UUID: MetricSnapshot]
}

enum DemoDataProvider {
    static func makeData(scenario: DemoScenario, basedOn profile: CreatorProfile, now: Date) -> PostloreData {
        DemoSeeder.build(scenario: scenario, profile: profile, now: now)
    }
}
