import Foundation
import Testing
@testable import DevOwlCore

/// A throwaway fake home directory for each test.
final class TempHome {
    let url: URL
    init() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("owl-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir
    }
    deinit { try? FileManager.default.removeItem(at: url) }

    @discardableResult
    func file(_ path: String, bytes: Int = 10_000, modified: Date? = nil) throws -> URL {
        let file = url.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 7, count: bytes).write(to: file)
        if let modified { try FileManager.default.setAttributes([.modificationDate: modified], ofItemAtPath: file.path) }
        return file
    }

    func touch(_ path: String, _ date: Date) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.appendingPathComponent(path).path)
    }
}

let oldDate = Date(timeIntervalSinceNow: -90 * 86_400)

@Test func parsesDockerSizes() {
    #expect(JunkScanner.parseDockerSize("2.31GB (56%)") == 2_310_000_000)
    #expect(JunkScanner.parseDockerSize("512.4MB") == 512_400_000)
    #expect(JunkScanner.parseDockerSize("1.5kB") == 1_500)
    #expect(JunkScanner.parseDockerSize("0B (0%)") == 0)
    #expect(JunkScanner.parseDockerSize("garbage") == 0)
}

@Test func dockerReclaimableSkipsVolumes() {
    let output = """
    {"Active":"1","Reclaimable":"2GB (50%)","Size":"4GB","TotalCount":"3","Type":"Images"}
    {"Active":"0","Reclaimable":"100MB (100%)","Size":"100MB","TotalCount":"2","Type":"Containers"}
    {"Active":"1","Reclaimable":"9GB (90%)","Size":"10GB","TotalCount":"4","Type":"Local Volumes"}
    {"Active":"0","Reclaimable":"1GB","Size":"1GB","TotalCount":"10","Type":"Build Cache"}
    """
    #expect(JunkScanner.parseDockerReclaimable(output) == 3_100_000_000)
}

@Test func parsesUnavailableSimulators() {
    let json = """
    {"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-17-0":[
      {"udid":"AAA","isAvailable":false,"name":"iPhone 15"},
      {"udid":"BBB","isAvailable":true,"name":"iPhone 15 Pro"}]}}
    """
    #expect(JunkScanner.parseUnavailableSimulators(json) == ["AAA"])
}

@Test func findsOnlyStaleNodeModulesBesideAPackageJSON() async throws {
    let home = try TempHome()
    // Stale project
    try home.file("code/old-app/package.json", modified: oldDate)
    try home.file("code/old-app/node_modules/left-pad/index.js", bytes: 50_000)
    // Nested node_modules inside a stale one isn't reported separately
    try home.file("code/old-app/node_modules/dep/package.json", modified: oldDate)
    try home.file("code/old-app/node_modules/dep/node_modules/x/index.js")
    try home.touch("code/old-app/node_modules/dep/node_modules", oldDate)
    try home.touch("code/old-app/node_modules", oldDate) // after its contents are written
    // Fresh project
    try home.file("code/new-app/package.json")
    try home.file("code/new-app/node_modules/react/index.js")
    // node_modules without a package.json (not a project) is ignored
    try home.file("code/weird/node_modules/x.js", modified: oldDate)
    try home.touch("code/weird/node_modules", oldDate)

    let rule = DefaultRules.all.first { $0.id == "node-modules-stale" }!
    let result = await JunkScanner(options: ScanOptions(home: home.url)).scan(rule)

    #expect(result.items.count == 1)
    #expect(result.items.first?.url.path.hasSuffix("/code/old-app/node_modules") == true)
    #expect(result.bytes >= 50_000)
}

@Test func oneWalkFindsEveryArtifactKindIncludingHiddenOnes() async throws {
    let home = try TempHome()
    try home.file("code/js/package.json", modified: oldDate)
    try home.file("code/js/node_modules/a.js")
    try home.touch("code/js/node_modules", oldDate)
    try home.file("code/swift/Package.swift", modified: oldDate)
    try home.file("code/swift/.build/debug/x.o", bytes: 40_000)
    try home.touch("code/swift/.build/debug", oldDate)
    try home.touch("code/swift/.build", oldDate)
    try home.file("code/rust/Cargo.toml", modified: oldDate)
    try home.file("code/rust/target/debug/app", bytes: 40_000)
    try home.touch("code/rust/target/debug", oldDate)
    try home.touch("code/rust/target", oldDate)
    // A "target" folder that isn't a Rust project is walked into, not reported.
    try home.file("docs/target/notes/package.json", modified: oldDate)
    try home.file("docs/target/notes/node_modules/b.js")
    try home.touch("docs/target/notes/node_modules", oldDate)
    // Hidden folders other than artifacts are skipped.
    try home.file(".hidden/app/package.json", modified: oldDate)
    try home.file(".hidden/app/node_modules/c.js")
    try home.touch(".hidden/app/node_modules", oldDate)

    let ids = ["node-modules-stale", "swiftpm-build-stale", "cargo-target-stale"]
    let rules = DefaultRules.all.filter { ids.contains($0.id) }
    let results = await JunkScanner(options: ScanOptions(home: home.url)).scan(rules)
    let found = Dictionary(uniqueKeysWithValues: results.map { ($0.rule.id, $0.items.map { $0.url.path }) })

    #expect(found["node-modules-stale"]?.count == 2)
    #expect(found["node-modules-stale"]?.contains { $0.hasSuffix("docs/target/notes/node_modules") } == true)
    #expect(found["swiftpm-build-stale"]?.first?.hasSuffix("code/swift/.build") == true)
    #expect(found["cargo-target-stale"]?.first?.hasSuffix("code/rust/target") == true)
}

@Test func measuresChildrenOfFixedPaths() async throws {
    let home = try TempHome()
    try home.file("Library/Developer/Xcode/DerivedData/AppA-abc/Build/x.o", bytes: 30_000)
    try home.file("Library/Developer/Xcode/DerivedData/AppB-def/Build/y.o", bytes: 70_000)
    let rule = DefaultRules.all.first { $0.id == "xcode-derived-data" }!
    let result = await JunkScanner(options: ScanOptions(home: home.url)).scan(rule)
    #expect(result.status == .ok)
    #expect(result.items.count == 2)
    #expect(result.items.first?.url.lastPathComponent == "AppB-def") // biggest first
}

@Test func skipsMarkerAndTinyLooseFilesInCaches() async throws {
    let home = try TempHome()
    try home.file(".gradle/caches/modules-2/files/a.jar", bytes: 30_000)
    try home.file(".gradle/caches/CACHEDIR.TAG", bytes: 100)
    try home.file(".gradle/caches/user-id.txt.lock", bytes: 100)
    try home.file(".gradle/caches/user-id.txt", bytes: 100)
    try home.file(".gradle/caches/small-note.bin", bytes: 5_000)
    try home.file(".gradle/caches/big-loose.bin", bytes: 2_000_000)
    let rule = DefaultRules.all.first { $0.id == "gradle-caches" }!
    let result = await JunkScanner(options: ScanOptions(home: home.url)).scan(rule)
    #expect(Set(result.items.map { $0.url.lastPathComponent }) == ["modules-2", "big-loose.bin"])
}

@Test func missingFoldersAreNotApplicable() async throws {
    let home = try TempHome()
    let rule = DefaultRules.all.first { $0.id == "xcode-archives" }!
    let result = await JunkScanner(options: ScanOptions(home: home.url)).scan(rule)
    if case .notApplicable = result.status {} else { Issue.record("expected notApplicable, got \(result.status)") }
}

@Test func cleanerRefusesPathsOutsideTheRule() throws {
    let home = try TempHome()
    let cleaner = Cleaner(options: ScanOptions(home: home.url))
    let derived = DefaultRules.all.first { $0.id == "xcode-derived-data" }!
    let nodeModules = DefaultRules.all.first { $0.id == "node-modules-stale" }!

    let inside = try home.file("Library/Developer/Xcode/DerivedData/App/x").deletingLastPathComponent()
    #expect(cleaner.isCovered(inside, by: derived))
    // The rule root itself and anything deeper or elsewhere are refused.
    #expect(!cleaner.isCovered(home.url.appendingPathComponent("Library/Developer/Xcode/DerivedData"), by: derived))
    #expect(!cleaner.isCovered(inside.appendingPathComponent("x"), by: derived))
    let documents = try home.file("Documents/thesis.pdf")
    #expect(!cleaner.isCovered(documents, by: derived))
    #expect(!cleaner.isCovered(URL(fileURLWithPath: "/usr/lib"), by: derived))

    // node_modules needs a package.json beside it.
    try home.file("code/app/package.json")
    try home.file("code/app/node_modules/a.js")
    #expect(cleaner.isCovered(home.url.appendingPathComponent("code/app/node_modules"), by: nodeModules))
    try home.file("code/other/node_modules/a.js")
    #expect(!cleaner.isCovered(home.url.appendingPathComponent("code/other/node_modules"), by: nodeModules))
}

@Test func cleanerRefusesSymlinks() throws {
    let home = try TempHome()
    let precious = try home.file("Documents/precious/file.txt").deletingLastPathComponent()
    let link = home.url.appendingPathComponent("Library/Developer/Xcode/DerivedData/trap")
    try FileManager.default.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: precious)
    let derived = DefaultRules.all.first { $0.id == "xcode-derived-data" }!
    #expect(!Cleaner(options: ScanOptions(home: home.url)).isCovered(link, by: derived))
}

@Test func cleanDeletesOnlyScannedItems() async throws {
    let home = try TempHome()
    try home.file("Library/Developer/Xcode/DerivedData/AppA/x", bytes: 20_000)
    try home.file("Library/Developer/Xcode/DerivedData/AppB/y", bytes: 20_000)
    let options = ScanOptions(home: home.url)
    let rule = DefaultRules.all.first { $0.id == "xcode-derived-data" }!
    let result = await JunkScanner(options: options).scan(rule)
    let onlyA = home.url.appendingPathComponent("Library/Developer/Xcode/DerivedData/AppA")
    let report = try await Cleaner(options: options).clean(result, only: [onlyA], mode: .delete)
    #expect(report.removed.count == 1)
    #expect(report.failures.isEmpty)
    #expect(!FileManager.default.fileExists(atPath: onlyA.path))
    #expect(FileManager.default.fileExists(atPath: home.url.appendingPathComponent("Library/Developer/Xcode/DerivedData/AppB").path))
}

@Test func historyComputesGrowth() throws {
    let home = try TempHome()
    let store = HistoryStore(fileURL: home.url.appendingPathComponent("history.json"), limit: 2)
    let first = Snapshot(date: Date(timeIntervalSince1970: 0), bytesByRule: ["a": 100, "b": 50])
    #expect(try store.record(first) == nil)
    let second = Snapshot(date: Date(timeIntervalSince1970: 100), bytesByRule: ["a": 300, "c": 10])
    let previous = try store.record(second)
    #expect(previous == first)
    #expect(HistoryStore.deltas(from: previous, to: second) == ["a": 200])
    try store.record(Snapshot(date: Date(timeIntervalSince1970: 200), bytesByRule: [:]))
    #expect(store.load().count == 2) // trimmed to limit
}

func day(_ n: Double) -> Date { Date(timeIntervalSince1970: 1_800_000_000 + n * 86_400) }

@Test func weeklyGrowthCountsIncreasesAndIgnoresCleaning() throws {
    let snapshots = [
        Snapshot(date: day(0), bytesByRule: ["gradle": 1_000, "npm": 500], freeBytes: 9_000),   // before the week
        Snapshot(date: day(2), bytesByRule: ["gradle": 3_000, "npm": 500], freeBytes: 7_000),   // +2000 gradle
        Snapshot(date: day(3), bytesByRule: ["gradle": 0, "npm": 600], freeBytes: 10_000),      // cleaned gradle, +100 npm
        Snapshot(date: day(5), bytesByRule: ["gradle": 1_000, "npm": 600, "new": 50], freeBytes: 9_000), // +1000 gradle
    ]
    // Week = days 1...8; it starts from the last scan at or before day 1 (day 0).
    let growth = try #require(HistoryStore.growth(in: snapshots, since: day(1)))
    #expect(growth.since == day(0))
    #expect(growth.addedByRule == ["gradle": 3_000, "npm": 100])
    #expect(growth.total == 3_100)
    #expect(growth.topGrowers().first?.ruleID == "gradle")
    #expect(growth.freeSpace.map(\.bytes) == [9_000, 7_000, 10_000, 9_000])
    #expect(growth.scanCount == 4)
}

@Test func growthWithShortHistoryStartsAtFirstScan() throws {
    let snapshots = [Snapshot(date: day(10), bytesByRule: ["a": 5])]
    let growth = try #require(HistoryStore.growth(in: snapshots, since: day(3)))
    #expect(growth.since == day(10))
    #expect(growth.total == 0)
    #expect(growth.scanCount == 1)
    #expect(HistoryStore.growth(in: [], since: day(3)) == nil)
}

@Test func readsHistoryWrittenBeforeFreeSpaceWasTracked() throws {
    let home = try TempHome()
    let file = home.url.appendingPathComponent("history.json")
    try Data(#"[{"date":"2026-12-01T10:00:00Z","bytesByRule":{"npm-cache":42}}]"#.utf8).write(to: file)
    let loaded = HistoryStore(fileURL: file).load()
    #expect(loaded.count == 1)
    #expect(loaded.first?.bytesByRule["npm-cache"] == 42)
    #expect(loaded.first?.freeBytes == nil)
}

@Test func rulesHaveUniqueIDs() {
    let ids = DefaultRules.all.map(\.id)
    #expect(Set(ids).count == ids.count)
}
