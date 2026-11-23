import Foundation
import UserNotifications

/// Notifies the user the moment an AWS call comes back "Not Authorized".
actor SessionExpiryMonitor {
    static let shared = SessionExpiryMonitor()

    private var lastNotifiedAt: Date?
    private let cooldown: TimeInterval = 5 * 60

    private init() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func reportNotAuthorized() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .awsRequestNotAuthorized, object: nil)
        }
        let now = Date()
        if let last = lastNotifiedAt, now.timeIntervalSince(last) < cooldown {
            return
        }
        lastNotifiedAt = now
        notify()
    }

    nonisolated private func notify() {
        let content = UNMutableNotificationContent()
        content.title = "AWS Session Expired"
        content.body = "Your AWS session is no longer authorized. Log in again to keep using AWS Visualizer."
        content.sound = .default
        let request = UNNotificationRequest(identifier: "aws-session-expired-\(Date().timeIntervalSince1970)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
