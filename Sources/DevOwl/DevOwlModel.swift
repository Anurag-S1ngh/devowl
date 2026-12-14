import AppKit
import Foundation
import Observation
import DevOwlCore

@MainActor
@Observable
final class DevOwlModel {
    var results: [RuleResult] = []
    var deltas: [String: Int64] = [:]
    /// New junk over the last 7 days (the headline "what's eating your disk this week").
    var weekly: Growth?

    /// True once history reaches back a (nearly) full week, so "this week" is accurate.
    var coversFullWeek: Bool {
        guard let since = weekly?.since else { return false }
        return since <= Date().addingTimeInterval(-6.5 * 86_400)
    }
    var isScanning = false
    var busyRules: Set<String> = []
    var lastScan: Date?
    var freeSpace: Int64?
    var message: String?
    /// Rule ids whose item list is expanded in the panel.
    var expanded: Set<String> = []
    /// Item paths the user unticked, per rule. Everything is selected by default.
    var deselected: [String: Set<String>] = [:]
    var isOnboarded = UserDefaults.standard.bool(forKey: DevOwlModel.onboardedKey)

    static let onboardedKey = "devowl.onboarded"
    /// Rules with at most this many items can be expanded to pick items.
    static let maxSelectableItems = 200
    /// Warn when free space drops below this.
    let lowSpaceThreshold: Int64 = 20 * 1_000_000_000
    private let history = HistoryStore()
    private var autoScanTask: Task<Void, Never>?
    private var freeSpaceTask: Task<Void, Never>?

    var reclaimable: Int64 {
        results.filter { $0.status == .ok }.reduce(0) { $0 + $1.bytes }
    }

    var isLowOnSpace: Bool {
        guard let freeSpace else { return false }
        return freeSpace < lowSpaceThreshold
    }

    /// Rules with something worth cleaning (≥ 1 MB), biggest first.
    var visibleResults: [RuleResult] {
        results.filter { $0.status == .ok && $0.bytes >= Self.minVisibleBytes }.sorted { $0.bytes > $1.bytes }
    }

    static let minVisibleBytes: Int64 = 1_000_000
    /// In "caution" rules, items used this recently start unticked.
    static let recentUseWindow: TimeInterval = 7 * 86_400

    /// Rules that couldn't be measured (e.g. Docker not running) — worth surfacing.
    var unavailableResults: [RuleResult] {
        results.filter { if case .unavailable = $0.status { return true } else { return false } }
    }

    var cleanRuleCount: Int {
        results.count - visibleResults.count - unavailableResults.count
    }

    // MARK: Lifecycle

    func start() {
        guard freeSpaceTask == nil else { return }
        freeSpace = DiskUsage.availableCapacity()
        freeSpaceTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                self?.freeSpace = DiskUsage.availableCapacity()
            }
        }
        weekly = history.growth(lastDays: 7)
        if isOnboarded {
            Alerts.requestPermission()
            startAutoScan()
        }
    }

    func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: Self.onboardedKey)
        isOnboarded = true
        Alerts.requestPermission()
        startAutoScan()
    }

    private func startAutoScan() {
        guard autoScanTask == nil else { return }
        autoScanTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.scan()
                try? await Task.sleep(for: .seconds(6 * 3600))
            }
        }
    }

    func scan() async {
        guard !isScanning else { return }
        isScanning = true
        defer { isScanning = false }
        let found = await JunkScanner().scan()
        let free = DiskUsage.availableCapacity()
        let snapshot = Snapshot(results: found, freeBytes: free)
        let previous = try? history.record(snapshot)
        deltas = HistoryStore.deltas(from: previous, to: snapshot)
        results = found
        lastScan = snapshot.date
        freeSpace = free
        weekly = history.growth(lastDays: 7)
        pruneSelection()
        Alerts.evaluate(previous: previous, current: snapshot, results: found,
                        lowSpaceThreshold: lowSpaceThreshold, reclaimable: reclaimable)
    }

    /// The name shown for a rule id (growth history may include rules no longer in the results).
    func ruleName(_ id: String) -> String {
        results.first { $0.id == id }?.rule.name ?? DefaultRules.all.first { $0.id == id }?.name ?? id
    }

    // MARK: Item selection

    func isSelectable(_ result: RuleResult) -> Bool {
        if case .command = result.rule.cleanup { return false }
        return (2...Self.maxSelectableItems).contains(result.items.count)
    }

    func toggleExpanded(_ result: RuleResult) {
        if expanded.contains(result.id) { expanded.remove(result.id) } else { expanded.insert(result.id) }
    }

    func isSelected(_ item: ScanItem, in result: RuleResult) -> Bool {
        !(deselected[result.id]?.contains(item.url.path) ?? false)
    }

    func toggle(_ item: ScanItem, in result: RuleResult) {
        var set = deselected[result.id] ?? []
        if set.contains(item.url.path) { set.remove(item.url.path) } else { set.insert(item.url.path) }
        deselected[result.id] = set
    }

    func selectedItems(_ result: RuleResult) -> [ScanItem] {
        result.items.filter { isSelected($0, in: result) }
    }

    func selectedBytes(_ result: RuleResult) -> Int64 {
        if case .command = result.rule.cleanup { return result.bytes }
        return selectedItems(result).reduce(0) { $0 + $1.bytes }
    }

    /// Forget unticked paths that no longer exist after a rescan, and untick anything in a
    /// "caution" rule that was used in the last week (deleting it would just cost a re-download).
    private func pruneSelection() {
        for (id, paths) in deselected {
            let current = Set(results.first { $0.id == id }?.items.map(\.url.path) ?? [])
            deselected[id] = paths.intersection(current)
        }
        let cutoff = Date().addingTimeInterval(-Self.recentUseWindow)
        for result in results where result.rule.safety == .caution && isSelectable(result) {
            let recent = result.items.filter { ($0.lastModified ?? .distantPast) > cutoff }.map(\.url.path)
            if !recent.isEmpty { deselected[result.id, default: []].formUnion(recent) }
        }
    }

    func isRecentlyUsed(_ item: ScanItem) -> Bool {
        (item.lastModified ?? .distantPast) > Date().addingTimeInterval(-Self.recentUseWindow)
    }

    /// Height the scrolling list needs (a ScrollView in a menu bar panel has no natural height).
    var listHeight: CGFloat {
        var height: CGFloat = 8
        for result in visibleResults + unavailableResults {
            height += RuleRow.height
            if expanded.contains(result.id) { height += CGFloat(result.items.count) * ItemRow.height + 8 }
        }
        if cleanRuleCount > 0 { height += 32 }
        return min(height, 440)
    }

    // MARK: Cleaning

    func clean(_ result: RuleResult) async {
        let items = selectedItems(result)
        if case .removeItems = result.rule.cleanup, items.isEmpty { return }
        guard let mode = confirm(result, items: items) else { return }
        busyRules.insert(result.id)
        defer { busyRules.remove(result.id) }
        do {
            let report = try await Cleaner().clean(result, only: Set(items.map(\.url)), mode: mode ?? .trash)
            let size = DiskUsage.format(report.bytes)
            switch report.mode {
            case .trash: message = "Moved \(size) to the Trash. Empty the Trash to free the space."
            case .delete, nil: message = "Freed \(size) from \(result.rule.name)."
            }
            if !report.failures.isEmpty {
                message! += " \(report.failures.count) item(s) couldn't be removed."
            }
        } catch {
            message = error.localizedDescription
        }
        // Re-measure just this rule so the list reflects reality.
        let fresh = await JunkScanner().scan(result.rule)
        if let index = results.firstIndex(where: { $0.id == fresh.id }) { results[index] = fresh }
        deselected[result.id] = nil
        freeSpace = DiskUsage.availableCapacity()
    }

    func reveal(_ result: RuleResult) {
        let urls = result.items.prefix(20).map(\.url)
        if urls.isEmpty { return }
        NSWorkspace.shared.activateFileViewerSelecting(Array(urls))
    }

    func reveal(_ item: ScanItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    /// Asks before cleaning. Returns how to remove items, or nil if cancelled.
    /// Safe caches default to deleting (frees space now); riskier items default to the Trash.
    private func confirm(_ result: RuleResult, items: [ScanItem]) -> RemovalMode?? {
        let alert = NSAlert()
        alert.messageText = "Clean \(result.rule.name)?"
        alert.alertStyle = result.rule.safety == .caution ? .warning : .informational

        switch result.rule.cleanup {
        case .command(let exe, let args):
            alert.informativeText = """
            About \(DiskUsage.format(result.bytes)) will be reclaimed by running:

            \(([exe] + args).joined(separator: " "))

            \(result.rule.summary)
            """
            alert.addButton(withTitle: "Clean")
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            return alert.runModal() == .alertFirstButtonReturn ? .some(nil) : nil

        case .removeItems:
            let total = items.reduce(0) { $0 + $1.bytes }
            var body = "\(DiskUsage.format(total)) in \(items.count) item(s):\n\n"
            body += items.prefix(6).map { "• \(Self.displayPath($0.url))  (\(DiskUsage.format($0.bytes)))" }.joined(separator: "\n")
            if items.count > 6 { body += "\n• …and \(items.count - 6) more" }
            body += "\n\n\(result.rule.summary)"
            body += "\n\nDeleting frees the space now. Moving to the Trash lets you undo, but frees nothing until you empty it."
            alert.informativeText = body

            let deleteFirst = result.rule.safety == .safe
            let order: [RemovalMode] = deleteFirst ? [.delete, .trash] : [.trash, .delete]
            for mode in order { alert.addButton(withTitle: mode == .delete ? "Delete" : "Move to Trash") }
            alert.addButton(withTitle: "Cancel")
            NSApp.activate(ignoringOtherApps: true)
            switch alert.runModal() {
            case .alertFirstButtonReturn: return .some(order[0])
            case .alertSecondButtonReturn: return .some(order[1])
            default: return nil
            }
        }
    }

    static func displayPath(_ url: URL) -> String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = url.path
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}
