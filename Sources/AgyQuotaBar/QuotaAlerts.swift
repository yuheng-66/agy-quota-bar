import AgyQuotaCore
import Foundation
import UserNotifications

@MainActor
final class QuotaAlerts: NSObject, UNUserNotificationCenterDelegate {
    private let settings = UserDefaults.standard
    private let center: UNUserNotificationCenter? = Bundle.main.bundleURL.pathExtension == "app" ? UNUserNotificationCenter.current() : nil
    private var previous: [String: Int]

    override init() {
        previous = settings.dictionary(forKey: "quotaAlertBaseline") as? [String: Int] ?? [:]
        super.init()
        center?.delegate = self
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func enable() async -> Bool {
        guard let center else { return false }
        return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
    }

    func record(
        account: String, id: String, fiveHour: QuotaBucket?, weekly: QuotaBucket?, enabled: Bool
    ) {
        var lines: [String] = []
        for (window, bucket) in [("5h", fiveHour), ("每週", weekly)] {
            guard let bucket else { continue }
            let key = "\(id)/\(window)"
            let crossed = QuotaThresholds.crossings(from: previous[key], to: bucket.remainingPercent)
            previous[key] = bucket.remainingPercent
            if !crossed.isEmpty {
                let thresholds = crossed.map { "\($0)%" }.joined(separator: "、")
                let reset = QuotaParser.formatResetTime(bucket.resetTimeRaw)
                let timing = reset == "—" ? "" : " · 重置 \(reset)"
                lines.append("\(window) 跌破 \(thresholds)，剩餘 \(bucket.remainingPercent)%\(timing)")
            }
        }
        settings.set(previous, forKey: "quotaAlertBaseline")
        guard enabled, !lines.isEmpty else { return }

        let content = UNMutableNotificationContent()
        content.title = "\(account) 額度偏低"
        content.body = lines.joined(separator: "\n")
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        Task { try? await center?.add(request) }
    }
}
