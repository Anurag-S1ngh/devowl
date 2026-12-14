import Foundation

public struct ScanItem: Sendable, Hashable, Codable {
    public let url: URL
    public let bytes: Int64
    public let lastModified: Date?
}

public enum RuleStatus: Sendable, Hashable {
    case ok
    /// The tool or folder this rule targets isn't present. Not an error.
    case notApplicable(String)
    /// The rule applies but couldn't be measured (e.g. Docker isn't running).
    case unavailable(String)
}

public struct RuleResult: Sendable, Identifiable {
    public let rule: Rule
    public let items: [ScanItem]
    public let bytes: Int64
    public let status: RuleStatus
    public var id: String { rule.id }

    public init(rule: Rule, items: [ScanItem], bytes: Int64? = nil, status: RuleStatus = .ok) {
        self.rule = rule
        self.items = items.sorted { $0.bytes > $1.bytes }
        self.bytes = bytes ?? items.reduce(0) { $0 + $1.bytes }
        self.status = status
    }
}

/// A kind of project artifact: a folder called `name` sitting next to a `marker` file.
public struct ArtifactSpec: Hashable, Sendable {
    public let name: String
    public let marker: String
}

typealias ArtifactIndex = [ArtifactSpec: [URL]]

extension Rule {
    var artifactSpec: ArtifactSpec? {
        if case .projectArtifacts(let name, let marker, _) = target { return ArtifactSpec(name: name, marker: marker) }
        return nil
    }
}

public struct ScanOptions: Sendable {
    /// Where to look for project artifacts like node_modules.
    public var projectRoots: [URL]
    /// How deep to walk below each root looking for projects.
    public var maxProjectDepth: Int
    public var home: URL
    public var now: Date

    public init(projectRoots: [URL]? = nil, maxProjectDepth: Int = 6,
                home: URL = FileManager.default.homeDirectoryForCurrentUser, now: Date = Date()) {
        self.home = home
        self.projectRoots = projectRoots ?? [home]
        self.maxProjectDepth = maxProjectDepth
        self.now = now
    }
}

public struct JunkScanner: Sendable {
    public let options: ScanOptions

    public init(options: ScanOptions = ScanOptions()) {
        self.options = options
    }

    /// Scans every rule concurrently. All project-artifact rules share a single walk of the disk.
    public func scan(_ rules: [Rule] = DefaultRules.all) async -> [RuleResult] {
        let specs = Set(rules.compactMap(\.artifactSpec))
        let index: ArtifactIndex? = specs.isEmpty ? nil : await Task.detached(priority: .userInitiated) {
            self.buildIndex(specs)
        }.value
        return await withTaskGroup(of: RuleResult.self) { group in
            for rule in rules {
                group.addTask { await self.scan(rule, index: index) }
            }
            var results: [RuleResult] = []
            for await result in group { results.append(result) }
            let order = Dictionary(uniqueKeysWithValues: rules.enumerated().map { ($1.id, $0) })
            return results.sorted { (order[$0.rule.id] ?? 0) < (order[$1.rule.id] ?? 0) }
        }
    }

    public func scan(_ rule: Rule) async -> RuleResult {
        await scan(rule, index: nil)
    }

    func scan(_ rule: Rule, index: ArtifactIndex?) async -> RuleResult {
        switch rule.target {
        case .paths(let paths, let children):
            return scanPaths(rule, paths: paths, children: children)
        case .projectArtifacts(let name, let marker, let staleDays):
            let spec = ArtifactSpec(name: name, marker: marker)
            let found = index?[spec] ?? buildIndex([spec])[spec] ?? []
            return measureArtifacts(rule, found: found, marker: marker, staleDays: staleDays)
        case .unavailableSimulators:
            return await scanUnavailableSimulators(rule)
        case .docker:
            return await scanDocker(rule)
        }
    }

    // MARK: Fixed paths

    static let minLooseFileBytes: Int64 = 1_000_000

    /// Files tools use to mark or lock a cache. Removing them frees nothing and can confuse the tool.
    static func isMarkerFile(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        return name == ".DS_Store" || name == "CACHEDIR.TAG" || name.hasSuffix(".lock")
            || name == "user-id.txt"
    }

    func scanPaths(_ rule: Rule, paths: [String], children: Bool) -> RuleResult {
        let fm = FileManager.default
        var items: [ScanItem] = []
        var anyExists = false
        for path in paths {
            let root = PathTools.expand(path, home: options.home)
            guard fm.fileExists(atPath: root.path) else { continue }
            anyExists = true
            if children {
                let kids = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey])) ?? []
                for kid in kids where !Self.isMarkerFile(kid) {
                    let size = DiskUsage.allocatedSize(of: kid)
                    let isDirectory = (try? kid.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    // Loose small files in a cache root are bookkeeping, not junk worth listing.
                    if !isDirectory && size < Self.minLooseFileBytes { continue }
                    if size > 0 { items.append(ScanItem(url: kid, bytes: size, lastModified: DiskUsage.modified(kid))) }
                }
            } else {
                let size = DiskUsage.allocatedSize(of: root)
                if size > 0 { items.append(ScanItem(url: root, bytes: size, lastModified: DiskUsage.modified(root))) }
            }
        }
        if !anyExists { return RuleResult(rule: rule, items: [], status: .notApplicable("Nothing here yet")) }
        return RuleResult(rule: rule, items: items)
    }

    // MARK: Project artifacts (node_modules, target/)

    /// Folders that never contain code projects, or that macOS protects, are skipped
    /// to keep the walk fast and avoid needless permission prompts.
    static let skippedTopLevel: Set<String> = ["Library", "Applications", "Pictures", "Music", "Movies", "Public"]

    func buildIndex(_ specs: Set<ArtifactSpec>) -> ArtifactIndex {
        var index: ArtifactIndex = [:]
        for root in options.projectRoots {
            let found = Self.findArtifacts(specs, under: root, maxDepth: options.maxProjectDepth,
                                           skipTopLevel: root.standardizedFileURL == options.home.standardizedFileURL)
            index.merge(found) { $0 + $1 }
        }
        return index
    }

    func measureArtifacts(_ rule: Rule, found: [URL], marker: String, staleDays: Int) -> RuleResult {
        let cutoff = options.now.addingTimeInterval(-Double(staleDays) * 86_400)
        var items: [ScanItem] = []
        for dir in found {
            guard let modified = Self.lastTouched(artifact: dir, marker: marker), modified < cutoff else { continue }
            let size = DiskUsage.allocatedSize(of: dir)
            if size > 0 { items.append(ScanItem(url: dir, bytes: size, lastModified: modified)) }
        }
        return RuleResult(rule: rule, items: items)
    }

    /// One walk of `root` that finds every kind of artifact in `specs` (e.g. `node_modules`
    /// beside `package.json`, `.build` beside `Package.swift`). Never descends into a match,
    /// into `node_modules`, or into other hidden folders.
    static func findArtifacts(_ specs: Set<ArtifactSpec>, under root: URL,
                              maxDepth: Int, skipTopLevel: Bool) -> ArtifactIndex {
        let fm = FileManager.default
        let byName = Dictionary(grouping: specs, by: \.name)
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                                         options: [.skipsPackageDescendants]) else { return [:] }
        var found: ArtifactIndex = [:]
        while let url = walker.nextObject() as? URL {
            let name = url.lastPathComponent
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values?.isDirectory == true, values?.isSymbolicLink != true else { continue }
            if skipTopLevel, walker.level == 1, skippedTopLevel.contains(name) {
                walker.skipDescendants(); continue
            }
            if let candidates = byName[name] {
                let parent = url.deletingLastPathComponent()
                let matches = candidates.filter { fm.fileExists(atPath: parent.appendingPathComponent($0.marker).path) }
                for spec in matches { found[spec, default: []].append(url) }
                if !matches.isEmpty { walker.skipDescendants(); continue }
            }
            // Dependency folders and hidden folders (.git, caches) never contain projects worth walking.
            if name == "node_modules" || name.hasPrefix(".") || walker.level >= maxDepth {
                walker.skipDescendants()
            }
        }
        return found
    }

    /// The most recent of the artifact's own date and the project's marker file date.
    /// Installs touch the artifact folder; edits to dependencies touch the marker.
    static func lastTouched(artifact: URL, marker: String) -> Date? {
        let markerURL = artifact.deletingLastPathComponent().appendingPathComponent(marker)
        return [DiskUsage.modified(artifact), DiskUsage.modified(markerURL)].compactMap { $0 }.max()
    }

    // MARK: Simulators

    func scanUnavailableSimulators(_ rule: Rule) async -> RuleResult {
        guard let out = try? await Shell.run("xcrun", ["simctl", "list", "devices", "unavailable", "-j"]),
              out.succeeded else {
            return RuleResult(rule: rule, items: [], status: .notApplicable("Xcode isn't installed"))
        }
        let devicesRoot = options.home.appendingPathComponent("Library/Developer/CoreSimulator/Devices")
        let items = Self.parseUnavailableSimulators(out.stdout).compactMap { udid -> ScanItem? in
            let dir = devicesRoot.appendingPathComponent(udid)
            guard FileManager.default.fileExists(atPath: dir.path) else { return nil }
            return ScanItem(url: dir, bytes: DiskUsage.allocatedSize(of: dir), lastModified: DiskUsage.modified(dir))
        }
        return RuleResult(rule: rule, items: items)
    }

    static func parseUnavailableSimulators(_ json: String) -> [String] {
        struct List: Decodable {
            struct Device: Decodable { let udid: String; let isAvailable: Bool? }
            let devices: [String: [Device]]
        }
        guard let list = try? JSONDecoder().decode(List.self, from: Data(json.utf8)) else { return [] }
        return list.devices.values.flatMap { $0 }.filter { $0.isAvailable != true }.map(\.udid)
    }

    // MARK: Docker

    func scanDocker(_ rule: Rule) async -> RuleResult {
        guard Shell.locate("docker") != nil else {
            return RuleResult(rule: rule, items: [], status: .notApplicable("Docker isn't installed"))
        }
        guard let out = try? await Shell.run("docker", ["system", "df", "--format", "{{json .}}"]), out.succeeded else {
            return RuleResult(rule: rule, items: [], status: .unavailable("Docker isn't running"))
        }
        return RuleResult(rule: rule, items: [], bytes: Self.parseDockerReclaimable(out.stdout))
    }

    /// Sums the Reclaimable column of `docker system df --format '{{json .}}'`, skipping volumes.
    static func parseDockerReclaimable(_ output: String) -> Int64 {
        struct Row: Decodable { let `Type`: String; let Reclaimable: String }
        var total: Int64 = 0
        for line in output.split(separator: "\n") {
            guard let row = try? JSONDecoder().decode(Row.self, from: Data(line.utf8)) else { continue }
            if row.Type.localizedCaseInsensitiveContains("volume") { continue }
            total += parseDockerSize(row.Reclaimable)
        }
        return total
    }

    /// Parses Docker's human sizes ("2.31GB (56%)", "512.4MB", "0B"). Docker uses decimal units.
    static func parseDockerSize(_ text: String) -> Int64 {
        let token = text.split(separator: " ").first.map(String.init) ?? ""
        let units: [(String, Double)] = [("TB", 1e12), ("GB", 1e9), ("MB", 1e6), ("kB", 1e3), ("KB", 1e3), ("B", 1)]
        for (suffix, factor) in units where token.hasSuffix(suffix) {
            guard let value = Double(token.dropLast(suffix.count)) else { return 0 }
            return Int64(value * factor)
        }
        return 0
    }
}

public enum DiskUsage {
    /// Bytes actually allocated on disk for a file or a whole directory tree.
    public static func allocatedSize(of url: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey, .isDirectoryKey]
        guard let values = try? url.resourceValues(forKeys: keys) else { return 0 }
        if values.isDirectory != true {
            return Int64(values.totalFileAllocatedSize ?? values.fileAllocatedSize ?? 0)
        }
        guard let walker = FileManager.default.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: []) else { return 0 }
        var total: Int64 = 0
        while let file = walker.nextObject() as? URL {
            guard let v = try? file.resourceValues(forKeys: keys), v.isRegularFile == true else { continue }
            total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
        }
        return total
    }

    public static func modified(_ url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    /// Free space as macOS reports it to users (includes purgeable space).
    public static func availableCapacity(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> Int64? {
        guard let values = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]) else { return nil }
        return values.volumeAvailableCapacityForImportantUsage
    }

    public static func format(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
