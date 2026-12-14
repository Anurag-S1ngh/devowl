import Foundation

/// How risky it is to remove what a rule finds.
public enum Safety: String, Codable, Sendable {
    /// Regenerated automatically by the owning tool (build caches, download caches).
    case safe
    /// Recoverable, but costs time or may matter to the user (archives, stale projects, Docker images).
    case caution
}

/// Where a rule looks for reclaimable space.
public enum RuleTarget: Codable, Sendable, Hashable {
    /// Fixed locations (`~` is expanded). When `itemsAreChildren` is true, each
    /// immediate child of the path is a separate item; otherwise the path itself is one item.
    case paths([String], itemsAreChildren: Bool)
    /// Directories named `directoryName` under the scan roots that sit next to a
    /// `marker` file (e.g. `node_modules` beside `package.json`) and haven't been
    /// touched for `staleDays`.
    case projectArtifacts(directoryName: String, marker: String, staleDays: Int)
    /// Simulator devices Xcode reports as unavailable (their runtime is gone).
    case unavailableSimulators
    /// Docker's own reclaimable figure from `docker system df` (excludes volumes).
    case docker
}

/// How a rule frees space.
public enum RuleCleanup: Codable, Sendable, Hashable {
    /// Move (or delete) the scanned items. Paths are re-validated against the rule first.
    case removeItems
    /// Run the owning tool's own cleanup command. `executable` is looked up by name.
    case command(executable: String, arguments: [String])
}

/// One cleanup target, defined as data so rules can be published, reviewed and extended.
public struct Rule: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let name: String
    public let group: String
    public let summary: String
    public let safety: Safety
    public let target: RuleTarget
    public let cleanup: RuleCleanup

    public init(id: String, name: String, group: String, summary: String,
                safety: Safety, target: RuleTarget, cleanup: RuleCleanup) {
        self.id = id
        self.name = name
        self.group = group
        self.summary = summary
        self.safety = safety
        self.target = target
        self.cleanup = cleanup
    }
}

public enum PathTools {
    public static func expand(_ path: String, home: URL = FileManager.default.homeDirectoryForCurrentUser) -> URL {
        if path == "~" { return home }
        if path.hasPrefix("~/") {
            return home.appendingPathComponent(String(path.dropFirst(2)), isDirectory: true)
        }
        return URL(fileURLWithPath: path, isDirectory: true)
    }
}
