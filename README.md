<img src="Resources/AppIcon.png" width="128" alt="DevOwl icon">

# DevOwl

**What's eating your disk this week?** DevOwl watches the developer junk on your Mac,
tells you what's growing, and cleans it safely when you say so. Free and open source.

- **Watches, not just cleans.** Every scan is remembered, so DevOwl can show
  *"+3.2 GB of new dev junk this week: Gradle +2.1 GB, Bun +800 MB"*, the free-space trend,
  and a notification when one tool suddenly balloons or your disk runs low.
- **Knows developer junk.** Xcode DerivedData and simulators, stale `node_modules`, Rust `target/`,
  Swift `.build`, npm / Bun / Yarn / pip / uv / Homebrew / Gradle caches, Docker build cache and images.
- **Careful by default.** Only projects untouched for 30+ days, recently used cache items start
  unticked, Docker volumes are never touched, and nothing is removed without asking.

<img src="docs/screenshot.png" width="420" alt="DevOwl's menu bar panel listing reclaimable developer caches, with Gradle expanded to pick items">

> On my own Mac the first scan found **16 GB** of developer junk with only **8 GB free**.
> Check yours without installing anything: `./scripts/devjunk.sh` (read-only).

## Install

### Download
1. Download `DevOwl-x.y.z.zip` from [Releases](../../releases), unzip, and drag **DevOwl.app** to Applications.
2. DevOwl isn't notarised by Apple yet (that needs a paid developer account), so macOS blocks the first launch.
   Allow it once, either way:
   - Open DevOwl, click **Done**, then go to **System Settings → Privacy & Security** and click **Open Anyway**, or
   - Run `xattr -dr com.apple.quarantine /Applications/DevOwl.app`, then open it.

### Build from source (no warning)
Requires macOS 14+ and Swift 6 (Xcode or the Command Line Tools).

```bash
git clone <this repo> devowl && cd devowl
./scripts/bundle.sh
open dist/DevOwl.app
```

## Is it safe?

DevOwl deletes files, so here's exactly how it decides what it may touch:

- **Rules are data.** Every location DevOwl knows about is listed in
  [`Sources/DevOwlCore/DefaultRules.swift`](Sources/DevOwlCore/DefaultRules.swift). Print them with `swift run devowl-scan rules`.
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
swift run devowl-scan                    # report
swift run devowl-scan growth             # what grew over the last 7 days (or: growth 30)
swift run devowl-scan --json             # machine-readable report
swift run devowl-scan rules              # rule definitions
swift run devowl-scan clean npm-cache    # clean one rule (asks first; --delete skips the Trash)
```

## Development

| Path | What |
|---|---|
| `Sources/DevOwlCore` | Engine: rules, scanner, cleaner, history |
| `Sources/DevOwl` | SwiftUI menu bar app |
| `Sources/DevOwlCLI` | `devowl-scan` CLI |
| `Tests/DevOwlCoreTests` | Swift Testing suite |
| `scripts/` | `test.sh`, `bundle.sh`, `release.sh`, `devjunk.sh` |

```bash
./scripts/test.sh                       # tests (also works with only the Command Line Tools)
VERSION=0.1.0 ./scripts/release.sh      # build dist/DevOwl-0.1.0.zip for a GitHub Release
```

### Adding a rule
Add a `Rule` to `DefaultRules.all` with a unique `id`, choose a `target`
(`.paths`, `.projectArtifacts`, …), a `cleanup`, and `safety: .safe` only if the owning tool
regenerates the data automatically. Add a test in `Tests/DevOwlCoreTests`. PRs welcome.

## Licence
MIT. See [LICENSE](LICENSE).
