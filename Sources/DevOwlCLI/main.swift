import Foundation
import DevOwlCore

// devowl-scan — command-line front end for DevOwl's engine.
//
//   devowl-scan                      scan and print a report
//   devowl-scan --json               scan and print JSON
//   devowl-scan rules                print the rule definitions as JSON
//   devowl-scan clean <rule-id>      clean one rule (asks first; --yes to skip, --delete to skip the Trash)

let args = Array(CommandLine.arguments.dropFirst())

func printUsage() {
    print("""
    usage: devowl-scan [--json]
           devowl-scan rules
           devowl-scan clean <rule-id> [--yes] [--delete]
    """)
}

func pad(_ s: String, _ width: Int) -> String {
    s.count >= width ? s : s + String(repeating: " ", count: width - s.count)
}

func signed(_ bytes: Int64) -> String {
    if bytes == 0 { return "±0" }
    return (bytes > 0 ? "+" : "−") + DiskUsage.format(abs(bytes))
}

switch args.first {
case "rules":
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    print(String(decoding: try encoder.encode(DefaultRules.all), as: UTF8.self))

case "clean":
    guard args.count >= 2, let rule = DefaultRules.all.first(where: { $0.id == args[1] }) else {
        print("Unknown rule. Run `devowl-scan rules` to list rule ids.")
        exit(2)
    }
    let mode: RemovalMode = args.contains("--delete") ? .delete : .trash
    let result = await JunkScanner().scan(rule)
    guard result.status == .ok, result.bytes > 0 else {
        print("\(rule.name): nothing to clean.")
        exit(0)
    }
    print("\(rule.name): \(DiskUsage.format(result.bytes)) in \(max(result.items.count, 1)) item(s).")
    for item in result.items.prefix(15) { print("  \(pad(DiskUsage.format(item.bytes), 10)) \(item.url.path)") }
    if result.items.count > 15 { print("  … and \(result.items.count - 15) more") }
    if !args.contains("--yes") {
        let action: String
        switch rule.cleanup {
        case .command(let exe, let a): action = "run `\(([exe] + a).joined(separator: " "))`"
        case .removeItems: action = mode == .trash ? "move these to the Trash" : "PERMANENTLY delete these"
        }
        print("DevOwl will \(action). Continue? [y/N] ", terminator: "")
        guard readLine()?.lowercased() == "y" else { print("Cancelled."); exit(0) }
    }
    do {
        let report = try await Cleaner().clean(result, mode: mode)
        print("Done: \(DiskUsage.format(report.bytes)) \(mode == .trash && report.mode != nil ? "moved to the Trash (empty it to free the space)" : "freed").")
        for failure in report.failures { print("  ! \(failure)") }
    } catch {
        print("Failed: \(error.localizedDescription)")
        exit(1)
    }

case nil, "--json":
    let started = Date()
    let results = await JunkScanner().scan()
    let snapshot = Snapshot(results: results)
    let store = HistoryStore()
    let previous = try? store.record(snapshot)
    let deltas = HistoryStore.deltas(from: previous, to: snapshot)

    if args.first == "--json" {
        struct Row: Encodable { let id, name, group, safety: String; let bytes: Int64; let items: Int; let status: String; let growth: Int64? }
        let rows = results.map { r -> Row in
            let status: String
            switch r.status {
            case .ok: status = "ok"
            case .notApplicable(let why), .unavailable(let why): status = why
            }
            return Row(id: r.rule.id, name: r.rule.name, group: r.rule.group, safety: r.rule.safety.rawValue,
                       bytes: r.bytes, items: r.items.count, status: status, growth: deltas[r.rule.id])
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try encoder.encode(rows), as: UTF8.self))
        exit(0)
    }

    print("🦉 DevOwl — developer junk report\n")
    print(pad("RULE", 26) + pad("SIZE", 11) + pad("ITEMS", 7) + pad("SAFETY", 9) + "SINCE LAST SCAN")
    for r in results {
        let size: String
        switch r.status {
        case .ok: size = r.bytes == 0 ? "clean" : DiskUsage.format(r.bytes)
        case .notApplicable: size = "—"
        case .unavailable(let why): size = "? (\(why))"
        }
        let growth = deltas[r.rule.id].map(signed) ?? ""
        print(pad(r.rule.name, 26) + pad(size, 11) + pad(r.items.isEmpty ? "" : "\(r.items.count)", 7)
              + pad(r.rule.safety.rawValue, 9) + growth)
    }
    print("\nTotal reclaimable: \(DiskUsage.format(snapshot.total))")
    if let free = DiskUsage.availableCapacity() { print("Free space:        \(DiskUsage.format(free))") }
    print(String(format: "Scanned in %.1fs. Clean a rule with: devowl-scan clean <rule-id>", Date().timeIntervalSince(started)))

default:
    printUsage()
    exit(2)
}
