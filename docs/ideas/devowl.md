# DevOwl

## Problem Statement
How might we help Mac developers get back and *keep* tens of gigabytes of disk
space eaten by dev tooling, without writing scripts or risking deleting the
wrong thing?

## Recommended Direction
A native SwiftUI menu bar app for developers. It scans the known dev-junk
locations (Xcode, simulators, Docker, node_modules, package-manager caches),
shows exactly what each one costs, and reclaims space safely: preview first,
then move to Trash or run the tool's own cleanup command. Each scan saves the
size of every category, so the app can show growth ("Simulators +9 GB since
last week") and warn before the disk fills up. Version 1 sells on cleaning; the
growth tracking is the reason people keep it installed and tell others.

Every cleanup target is defined as data (path or command, safety level, how to
estimate its size, how to clean it), not hard-coded. That keeps version 1 small,
makes it easy to publish the rules openly for trust, and means "256 GB Mac" and
"creator cache" rule sets can ship later without a rewrite.

Sold outside the App Store with a one-time licence (~$19–24 including a year of
updates). Scanning is free; cleaning is paid. Reaching buyers relies on the
builder being a developer: free `devjunk.sh` script → screenshot replies →
launch on Show HN, r/macapps and X.

**First data point (builder's own Mac, Dec 2026):** 16.1 GB reclaimable, with
only 8.75 GB free.

## Key Assumptions to Validate
- [ ] Developers typically have ≥20 GB reclaimable: share `scripts/devjunk.sh`;
      collect 30+ replies with totals.
- [ ] Developers will pay $19–24 despite free command-line tools: landing page
      with the price shown and a pre-order or "notify me at launch" button;
      aim for 100 signups / 10 pre-orders.
- [ ] Developers trust an indie app to delete files: ask 10 beta users; Trash
      by default; publish the rules (`devowl-scan rules`).
- [ ] Junk grows back fast enough for the watcher to matter: rescan weekly for
      4 weeks (history is already recorded) and log the growth.

## MVP Scope (~50 hours; 6–8 weeks at 5–10 hrs/week)
In:
- [x] Rules engine with 16 rules (Xcode, simulators, JS, Python, Rust, Homebrew,
      CocoaPods, Gradle, Docker)
- [x] Scanner, with a safety check (paths re-checked at removal, symlinks refused)
- [x] Clean → Trash, or run the tool's own command
- [x] Scan history + "since last scan" growth
- [x] Menu bar app (total in menu bar, per-rule list, low-space warning)
- [x] `devowl-scan` CLI + free `devjunk.sh` validation script
- [x] Per-item selection (choose which node_modules to clean)
- [x] Faster scan: one shared project walk (warm full scan ~5 s)
- [x] Delete-now vs Move-to-Trash choice; first-run welcome screen
- [x] SwiftPM `.build` + Swift package cache rules
- [x] Open-source release: MIT licence, README, CI, `release.sh`

## v0.2 (Dec 2026): growth tracking is the headline
- [x] Snapshots record free space; weekly growth = sum of increases between scans
      (cleaning mid-week doesn't hide growth)
- [x] "This week" card: new junk total and top 3 growers (free-space sparkline removed by request)
- [x] Rule rows show "+X this week"
- [x] Notifications: one tool grew ≥ 2 GB since the last scan, or free space just
      dropped below 20 GB (max once per topic per day)
- [x] `devowl-scan growth [days]`
- [x] Docker clean verified on OrbStack: build cache freed, 30 volumes untouched

## Decision (Dec 2026): launch free + open source first
No $99 Apple fee until there's proof of demand. Release unsigned on GitHub
(users click "Open Anyway" once), launch on Show HN / r/macapps.
If it gets traction: pay for Developer ID + notarisation and sell a signed
build with auto-updates (open source + paid convenience build).

## Later (only if traction)
- [ ] Developer ID signing + notarisation ($99/yr), Sparkle auto-updates
- [ ] Paid signed build / licensing (Lemon Squeezy or Paddle)
- [ ] Homebrew tap
- [ ] Landing page

## Not Doing (and Why)
- Mac App Store: sandboxing blocks the disk access this needs; revisit later
- Subscription: the research's #1 complaint; one-time pricing is the selling point
- General-user junk (system caches, mail attachments, "System Data"):
  CleanMyMac's turf; a later rule set
- Duplicate finder / uninstaller / malware scan: crowded, unrelated jobs
- Automatic background deletion: the app suggests and the user confirms
- Creator caches: those apps have built-in cleaners; a later rule set at most
- pnpm store: hard links make its size misleading; `pnpm store prune` later
- AI features, team licences, Windows/Linux

## Open Questions
- Full Disk Access isn't needed (confirmed: all rule paths are outside
  macOS-protected folders). But walking ~/Documents, ~/Desktop and ~/Downloads
  for node_modules triggers one macOS folder-access prompt each. Explain in
  onboarding, or let users pick project folders?
- Docker Desktop vs OrbStack vs Colima: test `docker system prune` on each
- Renamed Owl → DevOwl (Dec 2026): "Owl" clashed with macowl (a menu bar owl
  keep-awake app) and seemoo-lab/owl. DevOwl check: devowl.io GmbH (German
  WordPress-plugin company) and a small "The Dev Owl" GitHub org exist; no Mac apps.
  Low risk for a free tool; get a trademark check before selling. Domain: later.
- Competition found (Dec 2026): MAC-LIMPO, ClearDisk (free, open source, menu bar,
  dev caches), Mole ($19 app + 60k-star CLI), TidyBug (paid). DevOwl's edge:
  growth tracking ("what's eating your disk this week"), stale-only project
  cleanup, recently used items unticked by default.
- Payment provider payouts in your country
- Free tier: scan-only, or one free clean to build trust?
