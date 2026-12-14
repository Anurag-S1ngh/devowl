# DevOwl launch posts

Fill in the `[brackets]` after a week of real data, from the "This week" card
or `swift run devowl-scan growth`. Post Show HN first (weekday, ~8–10am US Eastern),
r/macapps the next day, X any time.

Before posting:
- [ ] Repo is public, README screenshot shows the "This week" card
- [ ] Release v0.2.0 has `DevOwl-0.2.0.zip` + `.sha256` attached
- [ ] Download the zip on another Mac (or new user account) and follow the README install steps
- [ ] Be around for 2–3 hours after posting to answer comments

---

## Show HN

**Title** (≤ 80 chars, no hype words; HN strips "Show HN:" styling otherwise):

> Show HN: DevOwl – a Mac menu bar app that shows what dev junk grew this week

**URL:** `[GITHUB_URL]`

**First comment** (post immediately after submitting):

> Hi HN, I built DevOwl because my MacBook kept hitting "disk almost full" and I never
> knew *why*. Running `docker system prune` and deleting DerivedData every few weeks
> fixed the symptom, but not the question of what was actually eating the space.
>
> DevOwl is a native SwiftUI menu bar app (1.8 MB, no Electron). It scans the usual
> developer caches (Xcode DerivedData and simulators, stale node_modules, Rust target/,
> Swift .build, npm/Bun/Yarn/pip/uv/Homebrew/Gradle caches, Docker build cache) every
> 6 hours and keeps the history. So instead of only "you have 9 GB of junk", it tells
> you "+[X] GB of new junk this week, [TOOL] +[Y] GB", and notifies you when one tool
> suddenly balloons.
>
> On my own Mac the first scan found 16 GB of junk with only 8 GB free. This week:
> [TOP GROWER LINE].
>
> Things I was careful about, since it deletes files:
> - Every location is a rule defined as data (one Swift file); paths are re-checked
>   against the rule right before removal, symlinks are refused
> - node_modules / target / .build are only offered when the project has been
>   untouched for 30+ days
> - Recently used cache items start unticked, Docker volumes are never touched
> - Nothing is removed without a confirmation that lists what goes
> - No network access, no account, no analytics
>
> There are other good cleaners (ClearDisk, MAC-LIMPO, Mole). DevOwl's angle is the
> watching: what grew, and since when.
>
> Caveat: it isn't notarised yet (that needs Apple's $99/yr program), so the first
> launch needs "Open Anyway", or build it from source with `./scripts/bundle.sh`.
> There's also a read-only shell script (`scripts/devjunk.sh`) if you just want to
> see your number without installing anything.
>
> MIT licensed. I'd love feedback, especially on rules I'm missing.

### Replies to have ready
- **"Why not just a shell script / cron?"** You can. `scripts/devjunk.sh` is exactly
  that for measuring. The app adds history, the "what grew" view, per-item selection
  and safety checks I didn't want to re-implement in bash.
- **"Is it safe?"** Point to the rules file and the safety section of the README;
  mention the test suite covers the "refuse paths outside the rule" and symlink cases.
- **"Why not notarised?"** It's a free side project; I'll pay for notarisation if
  people actually use it. Building from source avoids the warning.
- **"Does it need Full Disk Access?"** No. macOS asks once each for Desktop / Documents /
  Downloads because that's where it looks for old projects.
- **"Add X cache"** Thank them, ask for the path, open an issue, ship it fast.

---

## r/macapps

**Title:**

> [Free & open source] DevOwl – menu bar app that tells developers what's eating their disk this week

**Body:**

> My Mac kept running out of space and the culprit was always developer junk: Xcode
> builds, old node_modules, Bun/npm/Gradle caches, Docker build cache. Cleaning it was
> easy; knowing *what keeps growing* wasn't. So I built DevOwl.
>
> **What it does**
> - Lives in the menu bar, shows free space at a glance
> - Scans 18 kinds of developer junk every 6 hours
> - **"This week" view:** "+[X] GB of new dev junk: [TOOL] +[Y] GB, …"
> - Notification when one tool suddenly grows by 2 GB+, or you drop below 20 GB free
> - Clean per rule or tick individual items; caches can be deleted now, riskier items go to the Trash
>
> **Careful by default:** only projects untouched for 30+ days, recently used cache items
> start unticked, Docker volumes never touched, nothing removed without asking.
> No account, no network, no tracking.
>
> **Free, MIT licensed, native SwiftUI (1.8 MB).** macOS 14+.
>
> Download / source: [GITHUB_URL]
>
> Heads-up: it isn't notarised yet, so on first launch go to System Settings →
> Privacy & Security → Open Anyway (or build from source, steps in the README).
>
> [SCREENSHOT OF THE "THIS WEEK" CARD]
>
> Feedback welcome, especially caches I should add.

(r/macapps requires flair: pick "Free" / "Open Source" if available. Reply to every
comment in the first few hours.)

---

## X / Bluesky

**Post 1 (with the screenshot):**

> My Mac had 8 GB free and 16 GB of developer junk.
>
> So I built DevOwl: a free, open-source menu bar app that shows what dev junk grew
> *this week* (this week: [TOOL] +[Y] GB 👀) and cleans it safely.
>
> Native SwiftUI, 1.8 MB, no tracking.
> [GITHUB_URL]

**Post 2 (reply):**

> Don't want to install anything? Check your number with the read-only script:
> [RAW_URL_TO scripts/devjunk.sh]
>
> Reply with your total. Curious who has the worst node_modules graveyard.

---

## After launch: what to watch
- GitHub stars, Release download counts (Insights → Traffic), issues opened
- How many people reply with their devjunk.sh numbers (that validates the pain)
- Requests for a signed build or Homebrew: the signal that the $99 is worth it
