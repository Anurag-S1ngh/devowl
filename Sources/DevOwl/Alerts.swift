import DevOwlCore
import Foundation
import UserNotifications

/// Growth and low-space notifications, rate-limited so DevOwl never nags.
@MainActor
enum Alerts {
    /// Alert when one kind of junk grows at least this much between two scans.
    static let growthThreshold: Int64 = 2_000_000_000
    /// At most one alert per topic per day.
    static let cooldown: TimeInterval = 24 * 3600
    private static let lastSentKey = "devowl.alerts.lastSent"

    /// Notifications only work from a real .app bundle (not `swift run`).
    private static var isAvailable: Bool { Bundle.main.bundleIdentifier != nil }

    static func requestPermission() {
        guard isAvailable else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Decides what's worth telling the user after a scan.
    static func evaluate(previous: Snapshot?, current: Snapshot, results: [RuleResult],
                         lowSpaceThreshold: Int64, reclaimable: Int64) {
        guard isAvailable else { return }
        let names = Dictionary(uniqueKeysWithValues: results.map { ($0.rule.id, $0.rule.name) })

        // 1. Free space just dropped below the threshold.
        if let free = current.freeBytes, free < lowSpaceThreshold,
           previous?.freeBytes.map({ $0 >= lowSpaceThreshold }) ?? true {
            var body = "Only \(DiskUsage.format(free)) left on this Mac."
            if reclaimable >= 1_000_000_000 { body += " DevOwl can free up \(DiskUsage.format(reclaimable))." }
            send(topic: "low-space", title: "Running low on disk space", body: body)
        }

        // 2. Something grew a lot since the last scan.
        let deltas = HistoryStore.deltas(from: previous, to: current)
        if let (id, grew) = deltas.filter({ $0.value >= growthThreshold }).max(by: { $0.value < $1.value }) {
            let name = names[id] ?? id
            send(topic: "growth-\(id)", title: "\(name) grew \(DiskUsage.format(grew))",
                 body: "That's since the last scan. Open DevOwl from the menu bar to review it.")
        }
    }

    private static func send(topic: String, title: String, body: String) {
        var lastSent = UserDefaults.standard.dictionary(forKey: lastSentKey) as? [String: Date] ?? [:]
        if let last = lastSent[topic], Date().timeIntervalSince(last) < cooldown { return }
        lastSent[topic] = Date()
        UserDefaults.standard.set(lastSent, forKey: lastSentKey)

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: "devowl.\(topic)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
