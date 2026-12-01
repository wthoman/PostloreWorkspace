import Foundation
import UserNotifications

/// Local notifications only. Postlore never claims it fetched new analytics in the background.
final class NotificationService {
    static let shared = NotificationService()
    private let center = UNUserNotificationCenter.current()

    static let postIDKey = "postID"
    static let modeKey = "mode"
    private static let recapPrefix = "recap-"
    private static let schedulePrefix = "schedule-"

    func authorizationStatus() async -> UNAuthorizationStatus {
        await center.notificationSettings().authorizationStatus
    }

    /// Call only after the creator has seen why notifications help.
    func requestPermission() async -> Bool {
        do { return try await center.requestAuthorization(options: [.alert, .sound, .badge]) } catch { return false }
    }

    func scheduleRecapReminder(for post: Post, mode: DataMode, recapAt: Date, now: Date) {
        cancelRecapReminder(for: post.id)
        let interval = recapAt.timeIntervalSince(now)
        guard interval > 60 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Time to review your post"
        content.body = "“\(post.title)” is ready for its recap. Add your latest numbers first if you have them."
        content.sound = .default
        content.userInfo = [Self.postIDKey: post.id.uuidString, Self.modeKey: mode.rawValue]
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: Self.recapPrefix + post.id.uuidString, content: content, trigger: trigger))
    }

    func cancelRecapReminder(for postID: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [Self.recapPrefix + postID.uuidString])
    }

    func cancelAllRecapReminders() {
        center.getPendingNotificationRequests { [center] reqs in
            center.removePendingNotificationRequests(withIdentifiers: reqs.map(\.identifier).filter { $0.hasPrefix(Self.recapPrefix) })
        }
    }

    /// Weekly reminders on the creator's chosen days. Rescheduled whenever the schedule changes.
    func syncScheduleReminders(schedule: PostingSchedule, enabled: Bool) {
        center.removePendingNotificationRequests(withIdentifiers: Weekday.allCases.map { Self.schedulePrefix + "\($0.rawValue)" })
        guard enabled, !schedule.isPaused else { return }
        for day in schedule.preferredDays {
            var comps = DateComponents()
            comps.weekday = day.rawValue
            comps.hour = schedule.reminderHour
            comps.timeZone = schedule.timeZone
            let content = UNMutableNotificationContent()
            content.title = "Posting day"
            content.body = "Your next chapter starts here. Post when you're ready, then log it in Postlore."
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: Self.schedulePrefix + "\(day.rawValue)", content: content, trigger: trigger))
        }
    }
}

/// Routes notification taps into the app.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    var onOpenPost: ((UUID, DataMode) -> Void)?
    private var pending: (UUID, DataMode)?

    func attach() { UNUserNotificationCenter.current().delegate = self }

    func setHandler(_ handler: @escaping (UUID, DataMode) -> Void) {
        onOpenPost = handler
        if let p = pending { handler(p.0, p.1); pending = nil }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let raw = info[NotificationService.postIDKey] as? String, let id = UUID(uuidString: raw) else { return }
        let mode = (info[NotificationService.modeKey] as? String).flatMap(DataMode.init(rawValue:)) ?? .personal
        await MainActor.run {
            if let h = onOpenPost { h(id, mode) } else { pending = (id, mode) }
        }
    }
}
