import Foundation

/// Bytes found per rule at one point in time.
public struct Snapshot: Codable, Sendable, Equatable {
    public let date: Date
    public let bytesByRule: [String: Int64]

    public init(date: Date, bytesByRule: [String: Int64]) {
        self.date = date
        self.bytesByRule = bytesByRule
    }

    public init(date: Date = Date(), results: [RuleResult]) {
        self.date = date
        self.bytesByRule = Dictionary(uniqueKeysWithValues: results.filter { $0.status == .ok }.map { ($0.rule.id, $0.bytes) })
    }

    public var total: Int64 { bytesByRule.values.reduce(0, +) }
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

    public init(fileURL: URL = HistoryStore.defaultURL, limit: Int = 200) {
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

    /// Growth per rule from `previous` to `current`. Rules missing from `previous` are omitted.
    public static func deltas(from previous: Snapshot?, to current: Snapshot) -> [String: Int64] {
        guard let previous else { return [:] }
        var out: [String: Int64] = [:]
        for (id, bytes) in current.bytesByRule {
            if let before = previous.bytesByRule[id] { out[id] = bytes - before }
        }
        return out
    }
}
