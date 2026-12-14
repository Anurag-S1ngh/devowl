<img src="Resources/AppIcon.png" width="128" alt="Owl icon">

# Owl

**Free, open-source menu bar app that finds and safely cleans developer junk on your Mac.**

Xcode DerivedData, simulators, stale `node_modules`, Rust `target/`, Swift `.build`,
npm / Bun / Yarn / pip / uv / Homebrew / Gradle caches and Docker leftovers.
Owl shows your free space at a glance, tells you what's reclaimable, and tracks what grows between scans.

<img src="docs/screenshot.png" width="420" alt="Owl's menu bar panel listing reclaimable developer caches, with Gradle expanded to pick items">

> On my own Mac the first scan found **16 GB** of developer junk with only **8 GB free**.
> Check yours without installing anything: `./scripts/devjunk.sh` (read-only).

## Install

### Download
1. Download `Owl-x.y.z.zip` from [Releases](../../releases), unzip, and drag **Owl.app** to Applications.
2. Owl isn't notarised by Apple yet (that needs a paid developer account), so macOS blocks the first launch.
   Allow it once, either way:
   - Open Owl, click **Done**, then go to **System Settings → Privacy & Security** and click **Open Anyway**, or
   - Run `xattr -dr com.apple.quarantine /Applications/Owl.app`, then open it.

### Build from source (no warning)
Requires macOS 14+ and Swift 6 (Xcode or the Command Line Tools).

```bash
git clone <this repo> owl && cd owl
./scripts/bundle.sh
open dist/Owl.app
```

## Is it safe?

Owl deletes files, so here's exactly how it decides what it may touch:

- **Rules are data.** Every location Owl knows about is listed in
  [`Sources/OwlCore/DefaultRules.swift`](Sources/OwlCore/DefaultRules.swift). Print them with `swift run owlscan rules`.
- **Nothing is removed without asking.** You see the items and sizes first and can untick any of them.
  Caches can be deleted outright (frees space now); riskier items default to the Trash.
- **Every path is re-checked at removal time** against its rule. Symlinks and anything outside your
  home folder are refused.
- `node_modules`, `target/` and `.build` are only offered when a `package.json`, `Cargo.toml` or
  `Package.swift` sits beside them **and** the project hasn't been touched for 30+ days.
- Docker and simulators are cleaned only through their own tools
  (`docker system prune --all`, `xcrun simctl delete unavailable`). **Docker volumes are never touched.**
- No network access, no account, no analytics.

## Command line

```bash
swift run owlscan                    # report
swift run owlscan --json             # machine-readable report
swift run owlscan rules              # rule definitions
swift run owlscan clean npm-cache    # clean one rule (asks first; --delete skips the Trash)
```

## Development

| Path | What |
|---|---|
| `Sources/OwlCore` | Engine: rules, scanner, cleaner, history |
| `Sources/Owl` | SwiftUI menu bar app |
| `Sources/OwlCLI` | `owlscan` CLI |
| `Tests/OwlCoreTests` | Swift Testing suite |
| `scripts/` | `test.sh`, `bundle.sh`, `release.sh`, `devjunk.sh` |

```bash
./scripts/test.sh                       # tests (also works with only the Command Line Tools)
VERSION=0.1.0 ./scripts/release.sh      # build dist/Owl-0.1.0.zip for a GitHub Release
```

### Adding a rule
Add a `Rule` to `DefaultRules.all` with a unique `id`, choose a `target`
(`.paths`, `.projectArtifacts`, …), a `cleanup`, and `safety: .safe` only if the owning tool
regenerates the data automatically. Add a test in `Tests/OwlCoreTests`. PRs welcome.

## Licence
MIT. See [LICENSE](LICENSE).
