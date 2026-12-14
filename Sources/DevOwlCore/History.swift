import Foundation

/// Bytes found per rule at one point in time, plus the disk's free space then.
public struct Snapshot: Codable, Sendable, Equatable {
    public let date: Date
    public let bytesByRule: [String: Int64]
    /// Free space when the snapshot was taken. Missing in snapshots from before v0.2.
    public let freeBytes: Int64?

    public init(date: Date, bytesByRule: [String: Int64], freeBytes: Int64? = nil) {
        self.date = date
        self.bytesByRule = bytesByRule
        self.freeBytes = freeBytes
    }

    public init(date: Date = Date(), results: [RuleResult], freeBytes: Int64? = nil) {
        self.date = date
        self.bytesByRule = Dictionary(uniqueKeysWithValues: results.filter { $0.status == .ok }.map { ($0.rule.id, $0.bytes) })
        self.freeBytes = freeBytes
    }

    public var total: Int64 { bytesByRule.values.reduce(0, +) }
}

/// How much new junk appeared over a period.
public struct Growth: Sendable, Equatable {
    /// Start of the period actually covered (may be later than asked for if history is short).
    public let since: Date
    /// Bytes *added* per rule: the sum of increases between consecutive scans.
    /// Drops (from cleaning) are ignored, so cleaning mid-week doesn't hide growth.
    public let addedByRule: [String: Int64]
    /// Free space over the period, oldest first.
    public let freeSpace: [FreeSpacePoint]
    /// Number of scans in the period. Fewer than 2 means there's nothing to compare yet.
    public let scanCount: Int

    public var total: Int64 { addedByRule.values.reduce(0, +) }

    /// Rules that grew by at least `minBytes`, biggest first.
    public func topGrowers(minBytes: Int64 = 1) -> [(ruleID: String, bytes: Int64)] {
        addedByRule.filter { $0.value >= minBytes }.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    /// Growth below this is noise (lock files, metadata), not worth showing.
    public static let noticeableBytes: Int64 = 1_000_000
}

public struct FreeSpacePoint: Sendable, Equatable {
    public let date: Date
    public let bytes: Int64
}

/// Stores scan snapshots so DevOwl can show what's growing.
public struct HistoryStore: Sendable {
    public let fileURL: URL
    public let limit: Int

    public static var defaultURL: URL {
        let fm = FileManager.default
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let current = support.appendingPathComponent("DevOwl/history.json")
        // Carry history over from before the rename (the app used to be called "Owl").
        let legacy = support.appendingPathComponent("Owl/history.json")
        if !fm.fileExists(atPath: current.path), fm.fileExists(atPath: legacy.path) {
            try? fm.createDirectory(at: current.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? fm.moveItem(at: legacy, to: current)
            try? fm.removeItem(at: legacy.deletingLastPathComponent())
        }
        return current
    }

    /// ~4 months of 6-hourly scans plus manual rescans.
    public init(fileURL: URL = HistoryStore.defaultURL, limit: Int = 600) {
        self.fileURL = fileURL
        self.limit = limit
    }

    public func load() -> [Snapshot] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([Snapshot].self, from: data)) ?? []
    }

    /// Appends a snapshot and returns the previous one (if any) for comparison.
    @discardableResult
    public func record(_ snapshot: Snapshot) throws -> Snapshot? {
        var all = load()
        let previous = all.last
        all.append(snapshot)
        if all.count > limit { all.removeFirst(all.count - limit) }
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(all).write(to: fileURL, options: .atomic)
        return previous
    }

    /// Change per rule from `previous` to `current`. Rules missing from `previous` are omitted.
    public static func deltas(from previous: Snapshot?, to current: Snapshot) -> [String: Int64] {
        guard let previous else { return [:] }
        var out: [String: Int64] = [:]
        for (id, bytes) in current.bytesByRule {
            if let before = previous.bytesByRule[id] { out[id] = bytes - before }
        }
        return out
    }

    /// New junk added since `cutoff`. The period starts at the last scan at or before the
    /// cutoff (so a full week is covered once there's enough history), or at the first scan.
    public static func growth(in snapshots: [Snapshot], since cutoff: Date) -> Growth? {
        let sorted = snapshots.sorted { $0.date < $1.date }
        guard !sorted.isEmpty else { return nil }
        let start = sorted.lastIndex { $0.date <= cutoff } ?? 0
        let window = Array(sorted[start...])

        var added: [String: Int64] = [:]
        for (before, after) in zip(window, window.dropFirst()) {
            for (id, bytes) in after.bytesByRule {
                guard let previous = before.bytesByRule[id] else { continue }
                added[id, default: 0] += max(0, bytes - previous)
            }
        }
        let free = window.compactMap { s in s.freeBytes.map { FreeSpacePoint(date: s.date, bytes: $0) } }
        return Growth(since: window[0].date, addedByRule: added, freeSpace: free, scanCount: window.count)
    }

    public func growth(lastDays days: Int, now: Date = Date()) -> Growth? {
        Self.growth(in: load(), since: now.addingTimeInterval(-Double(days) * 86_400))
    }
}
