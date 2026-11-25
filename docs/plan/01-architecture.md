# 01 — Architecture, Stack, Build Pipeline

## 1. Constraints that drive every choice

1) Development machine is **Windows only**. No Mac.
2) iOS builds are produced by **GitHub Actions on a macOS runner as an unsigned `.ipa`**, then installed with **Sideloadly** using a **free Apple ID**. This is the proven pipeline from the existing `devin-remote/ios` project (XcodeGen `project.yml` + `xcodebuild CODE_SIGNING_ALLOWED=NO` + zip `Payload/`). Reuse it.
3) Swift 6.x toolchain is installed on the Windows machine, so pure-Swift packages can be compiled and unit-tested locally with `swift test`. UI code cannot be compiled locally; it is only verified by the CI build and on-device.
4) Home-screen widgets are required, which means a native WidgetKit extension. Therefore the iOS app is **native SwiftUI** (not a web wrapper).
5) A server is already available: an Azure VM. Sync goes through it.

## 2. Stack (decided)

1) **iOS/iPadOS app**: Swift 5.10 language mode, SwiftUI, minimum **iOS 17.0** (needed for interactive widgets and `Observable`). Universal (iPhone + iPad), `TARGETED_DEVICE_FAMILY "1,2"`.
2) **Local database**: SQLite via **GRDB.swift** (SPM, pin an exact 6.x or 7.x version at project start and record it in `AGENTS.md`). Database file lives in the App Group container so the widget extension can read it.
3) **Charts**: Apple **Swift Charts**. No third-party chart library.
4) **Widgets / Live Activity**: WidgetKit + AppIntents + ActivityKit.
5) **Calendars**: EventKit (read-only mirror).
6) **Project generation**: XcodeGen (`project.yml`), never a hand-edited `.xcodeproj` (it is git-ignored).
7) **Server**: Node.js 22 LTS + TypeScript + Fastify + SQLite (`better-sqlite3`), behind Caddy for HTTPS. See `02-sync-and-server.md`.
8) **Windows client (later)**: see `10-windows.md`.
9) No other third-party dependencies without product-owner approval. Each added dependency must be pinned and at least 7 days old.

## 3. Free-provisioning (Sideloadly) limits — design around these

1) Apps expire after **7 days** and must be re-signed (Sideloadly auto-refresh over Wi-Fi/USB). Therefore: data MUST survive reinstall. The local database is a cache of the server; after reinstall, pairing + full pull restores everything. Also provide manual JSON export.
2) **Not available**: push notifications (APNs), iCloud/CloudKit, Sign in with Apple, HealthKit, Siri intents donation requiring entitlements, App Store. Do not add these entitlements — the build will fail to sign.
3) **Available**: local notifications, background app refresh (`BGAppRefreshTask`), EventKit, Face ID (`LocalAuthentication`), Keychain, WidgetKit extension, AppIntents, ActivityKit Live Activities (local updates only).
4) **App Groups** are needed to share the database between app and widget. Sideloadly re-signs with a rewritten bundle ID and may rewrite the group ID. **This is risk R1 and is validated in milestone M0** (see `11-roadmap.md`). Rules to keep it working:
   1) Never hard-code the group ID string in Swift. Read it at runtime from the entitlements-derived Info.plist key `TandemAppGroup` (set via build setting), with fallback discovery: the first value of `com.apple.security.application-groups` read from the embedded provisioning profile.
   2) If M0 shows App Groups cannot work under Sideloadly, switch to the fallback in `08-widgets-notifications.md` §6 (widgets fetch a snapshot from the sync server).
5) Free accounts allow a limited number of App IDs per week (app + widget extension = 2). Do not add more extensions than the one widget extension.
6) Bundle IDs: app `com.tandem.app`, widget extension `com.tandem.app.widgets`, App Group `group.com.tandem.app`.

## 4. Repository layout

The code repo MUST live **outside OneDrive** (OneDrive has reverted source files mid-build in earlier projects). Location: `C:\dev\tandem` (git repo, private GitHub remote). The `plan/` folder in OneDrive is documentation only; copy it into the repo as `docs/plan/` at M0 and treat the repo copy as the source of truth afterwards.

```
tandem/
  AGENTS.md                     # build/test commands, pinned versions, pitfalls (keep updated)
  docs/plan/                    # these documents
  design/                       # logo, icon source, mockups (HTML), exported tokens
  core/                         # Swift package "TandemCore" — PURE Swift, Foundation only
    Package.swift
    Sources/TandemCore/
      Money/  Time/  Recurrence/  Finance/  Planner/  Focus/  Gym/  NL/  Sync/
    Tests/TandemCoreTests/
    Fixtures/                   # shared JSON test vectors (also used by Windows client later)
  ios/
    project.yml                 # XcodeGen
    Tandem/                     # app target
      App/  Shell/  Home/  Money/  Plan/  Focus/  Train/  Capture/  Settings/  DesignSystem/
    TandemData/                 # GRDB layer: schema, migrations, repositories, sync client (Apple-only)
    TandemWidgets/              # widget extension + Live Activity
    Shared/                     # code compiled into BOTH app and widget (snapshot models, intents, group ID lookup)
  server/                       # Node/TypeScript sync server
  windows/                      # later
  .github/workflows/
    ios.yml                     # builds unsigned Tandem.ipa artifact
    core.yml                    # swift test for TandemCore (ubuntu or macos runner)
    server.yml                  # server tests
```

## 5. Layering rules

1) `TandemCore` (pure): value types, calculations, parsers, engines. No GRDB, no SwiftUI, no UIKit, no `Date()` calls inside logic — the current time and time zone are always passed in (`now: Date, calendar: Calendar`) so tests are deterministic. Must compile on Windows and Linux.
2) `TandemData`: GRDB records mapping to Core types, migrations, repositories (`TransactionRepository`, `TaskRepository` …), observation (`ValueObservation`) exposed as `AsyncSequence`, and the sync client.
3) App features: SwiftUI views + `@Observable` view models. View models call repositories and Core functions. Views contain no business logic and no SQL.
4) Widget extension: reads through `TandemData` in read-only mode plus small write intents (toggle task, start focus). It links `TandemCore`, `TandemData`, `Shared`.
5) Dependency direction: App → TandemData → TandemCore. Never the reverse.

## 6. Data conventions (apply to every table and every platform)

1) **IDs**: UUID v4, lowercase, stored as TEXT. Generated on the client. Never reuse.
2) **Money**: `amount_minor INTEGER` (cents) + `currency TEXT` (ISO 4217, default `ZAR`). Core type `Money { minor: Int64, currency: String }`. Division (e.g. daily allowance) rounds **down** to the minor unit; percentages are computed as `Double` for display only and rounded to 1 decimal.
3) **Signs**: transaction amounts are stored **positive**; `type` (`expense|income|transfer`) carries direction.
4) **Instants** (a real moment: created_at, completed_at, focus segment start): INTEGER Unix epoch **milliseconds** UTC.
5) **Local dates** (a calendar day the user means: transaction date, due date, budget month): TEXT `YYYY-MM-DD`. Budget months: TEXT `YYYY-MM`. These never shift with time zone.
6) **Local times** (time-of-day for tasks/blocks/routines): TEXT `HH:mm` 24 h, paired with a local date; interpreted in the device's current time zone ("floating"). Tandem events additionally store `tz TEXT` (IANA) and are fixed to that zone.
7) **Durations**: INTEGER minutes (planner) or seconds (focus segments, timed exercises). Column suffix `_min` / `_sec`.
8) **Booleans**: INTEGER 0/1. **Enums**: TEXT snake_case values listed in the module docs. **Lists/JSON**: TEXT JSON only where stated.
9) **Sync columns on every synced table**: `id`, `created_at`, `updated_at` (ms, set on every local change), `deleted_at` (nullable ms; soft delete/tombstone), `rev INTEGER` (last server revision seen for this row, 0 if never synced), `dirty INTEGER` (1 = has unsynced local change). `rev` and `dirty` are local bookkeeping and are not part of the synced payload.
10) **Ordering**: user-sortable lists use `sort_order REAL` (fractional indexing: new position = midpoint of neighbours).
11) Soft-deleted rows are filtered out of every query by default (repository base query adds `deleted_at IS NULL`). Tombstones are purged locally 90 days after being synced.
12) Table and column names are `snake_case` and identical on iOS, server payloads, and Windows. The sync payload for a row is its columns as a JSON object (minus `rev`, `dirty`).

## 7. Recurrence (shared by tasks, time blocks, events, routines, scheduled transactions, program)

1) Stored as an RFC 5545 **RRULE string subset** in column `rrule TEXT` plus `series_start TEXT` (local date). Supported parts only: `FREQ=DAILY|WEEKLY|MONTHLY|YEARLY`, `INTERVAL`, `BYDAY` (MO..SU; for MONTHLY also `1MO`, `-1FR`), `BYMONTHDAY` (1..31, -1 = last day), `UNTIL` (local date), `COUNT`.
2) `BYMONTHDAY=31` in a shorter month resolves to the last day of that month (clamp, do not skip). Fortnightly = `FREQ=WEEKLY;INTERVAL=2`.
3) `TandemCore.Recurrence.occurrences(rule, seriesStart, in: dateRange) -> [LocalDate]` is the single implementation. Unit-test leap years, month-end clamping, COUNT/UNTIL, INTERVAL.
4) **Virtual occurrences, materialise on touch**: the series row is the template. Future occurrences are computed for display and are not stored. When the user completes, skips, edits or starts focus on one occurrence, a row is **materialised** with `series_id` and `occurrence_date`, overriding the virtual one for that date. "Edit this and following" = end the old series with `UNTIL` and create a new series.
5) Past virtual task occurrences that were never touched count as **missed** (shown in Overdue for 7 days, then hidden). Time blocks and routines simply lapse.

## 8. Build and install pipeline (iOS)

1) Push to `main` (or manual dispatch) runs `.github/workflows/ios.yml` on `macos-latest`: `brew install xcodegen`, `xcodegen` in `ios/`, then `xcodebuild -scheme Tandem -configuration Release -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO -derivedDataPath build build`, copy `Tandem.app` (containing `PlugIns/TandemWidgets.appex`) into `Payload/`, zip as `Tandem.ipa`, upload artifact (14-day retention).
2) The build is unsigned, but entitlements files (`Tandem.entitlements`, `TandemWidgets.entitlements`, both with the App Group) must still be referenced in `project.yml` so the signing tool can apply them. Validate in M0.
3) Local step: `gh run download` the artifact to `C:\dev\tandem\dist\Tandem.ipa`, then Sideloadly to the device. Record the exact Sideloadly options that worked (bundle ID handling, signing of app extensions) in `AGENTS.md` after M0.
4) Version: `CFBundleShortVersionString` = `0.<milestone>.<patch>`, `CFBundleVersion` = GitHub run number. Show both in Settings → About so Bjorn can confirm which build is on a device.
5) CI MUST also run `swift test` for `core/` and fail on test failure.
6) **One universal IPA** for iPhone and iPad (`TARGETED_DEVICE_FAMILY = 1,2`). There is no separate iPad build: the same binary adapts at runtime — compact size class (or iPhone idiom) → tab-bar layout; regular width → sidebar layout (09-design.md §5.4). Sideloadly installs the identical IPA on both devices; each device keeps its own notification settings and lock state. The widget extension is embedded in the same `.app`, so widgets exist on both devices from one install.

## 9. Testing strategy

1) **TandemCore unit tests** (run on Windows locally and in CI) are the main safety net: money maths, budget calculations, recurrence, NL parser (fixture-driven), Pomodoro planner, gym progression engine, sync merge rules. Fixtures in `core/Fixtures/*.json` are language-neutral so the Windows client reuses them.
2) **TandemData tests** (CI on macOS only): migrations from empty, repository queries, sync client against an in-process fake server.
3) **Server tests**: Node test runner; push/pull/conflict scenarios.
4) **UI**: no automated UI tests in v1. Each milestone has a manual on-device checklist in `11-roadmap.md`.
5) Because UI cannot be compiled on Windows, agents MUST keep views small, check every SwiftUI/WidgetKit API against iOS 17 availability, avoid speculative APIs, and treat a red CI build as top priority.

## 10. Settings storage

1) Synced settings (currency, week start, default account, theme, Pomodoro preferences, home card order …) live in the synced table `setting(id = key, value TEXT JSON)`.
2) Device-only settings (server URL; device token and passcode hash in Keychain; notification permission state) are never synced.

## 11. Security

1) Device token and passcode hash in Keychain (`kSecAttrAccessibleAfterFirstUnlock`, so background refresh and widgets work).
2) App lock: optional 6-digit passcode + Face ID (iPhone) / Touch ID (iPad), required on launch and after 5 minutes in background. Lock scope is a setting: `money_only` (default — Bjorn asked for it on the budgeting module specifically) or `whole_app`. With `money_only`, the Money tab, Money widgets' tap targets, money deep links and the expense/income Capture types require unlock, while everything else opens freely. Setting "Hide amounts in widgets" makes money widgets show `••••`.
3) Database file protection: `NSFileProtectionCompleteUntilFirstUserAuthentication`.
4) All server traffic is HTTPS with a valid certificate; do not add `NSAllowsArbitraryLoads`.

## 12. Data portability and demo seed

1) **Per-module packs.** Settings → Data offers Import / Export / Erase scoped to one module: `plan` (inbox, tasks, projects, routines), `schedule` (events, time blocks, recurring rules incl. scheduled transactions), `money` (accounts, categories, budgets, transactions), `train` (ladders, program, logs), plus `everything`. Format = one JSON file per pack, top-level `{ pack, version, exportedAt, data }`; imports validate `version`, merge by id (same conflict rule as sync), and report "imported N items, skipped M".
2) **Full export** = the same JSON format with all packs combined; this is also the manual backup path required by §3.1.
3) **Demo seed.** The app ships with a demo pack covering every module (used for testing and screenshots). Settings → Data → Demo data shows its state and can reload it; "Erase…" can clear any module or everything while keeping device settings.
4) **Authoring workflow.** Bjorn will dictate/approve real data (workouts, recurring bills, budgets) which we generate as import packs — so filling the app never requires manual entry. Pack files are kept in the repo under `design/packs/` (or `seeds/` once the code repo exists).
