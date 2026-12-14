import Foundation

public enum RemovalMode: String, Sendable, Codable {
    /// Move to the Trash. Recoverable, but space is only freed when the Trash is emptied.
    case trash
    /// Delete immediately.
    case delete
}

public struct CleanReport: Sendable {
    public let rule: Rule
    /// Estimated bytes reclaimed (or moved to the Trash).
    public let bytes: Int64
    public let removed: [URL]
    public let failures: [String]
    public let mode: RemovalMode?
}

public enum CleanerError: Error, LocalizedError {
    case outsideRule(URL)
    public var errorDescription: String? {
        switch self {
        case .outsideRule(let url): return "Refused to remove \(url.path): it isn't covered by this rule."
        }
    }
}

public struct Cleaner: Sendable {
    public let options: ScanOptions

    public init(options: ScanOptions = ScanOptions()) {
        self.options = options
    }

    /// Cleans what a scan found. Pass `only` to clean a subset of the scanned items.
    public func clean(_ result: RuleResult, only: Set<URL>? = nil, mode: RemovalMode = .trash) async throws -> CleanReport {
        switch result.rule.cleanup {
        case .command(let executable, let arguments):
            let out = try await Shell.run(executable, arguments)
            guard out.succeeded else { throw ShellError.failed(executable, out) }
            return CleanReport(rule: result.rule, bytes: result.bytes, removed: [], failures: [], mode: nil)

        case .removeItems:
            let wanted = only.map { Set($0.map(Self.key)) }
            let items = result.items.filter { wanted == nil || wanted!.contains(Self.key($0.url)) }
            var removed: [URL] = []
            var failures: [String] = []
            var bytes: Int64 = 0
            for item in items {
                do {
                    guard isCovered(item.url, by: result.rule) else { throw CleanerError.outsideRule(item.url) }
                    switch mode {
                    case .trash: try FileManager.default.trashItem(at: item.url, resultingItemURL: nil)
                    case .delete: try FileManager.default.removeItem(at: item.url)
                    }
                    removed.append(item.url)
                    bytes += item.bytes
                } catch {
                    failures.append("\(item.url.path): \(error.localizedDescription)")
                }
            }
            return CleanReport(rule: result.rule, bytes: bytes, removed: removed, failures: failures, mode: mode)
        }
    }

    /// Compares files by normalised path, so `.../AppA` and `.../AppA/` match.
    static func key(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    /// Safety net: re-checks, at removal time, that a path is exactly what the rule allows.
    /// Guards against stale scan results, symlink tricks and future bugs in rule code.
    public func isCovered(_ url: URL, by rule: Rule) -> Bool {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        let home = options.home.standardizedFileURL.resolvingSymlinksInPath().path
        guard path.hasPrefix(home + "/") else { return false }

        // Never follow a symlink: the item itself must be a real file or folder.
        if let isLink = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink, isLink { return false }

        switch rule.target {
        case .paths(let paths, let children):
            return paths.contains { raw in
                let root = PathTools.expand(raw, home: options.home).standardizedFileURL.resolvingSymlinksInPath().path
                if children {
                    return (path as NSString).deletingLastPathComponent == root
                }
                return path == root
            }
        case .projectArtifacts(let name, let marker, _):
            guard url.lastPathComponent == name else { return false }
            let markerPath = url.deletingLastPathComponent().appendingPathComponent(marker).path
            return FileManager.default.fileExists(atPath: markerPath)
        case .unavailableSimulators, .docker:
            return false // cleaned via the tool's own command only
        }
    }
}
