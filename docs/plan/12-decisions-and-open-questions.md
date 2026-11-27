# 12 — Decisions and Open Questions

This file wins over every other document when they disagree. Agents: do not relitigate **Decided** items; do not guess **Open** items — ask Bjorn.

## 1. Decided

1) **D1 Name**: Tandem (chosen by Bjorn). Logo supplied: `design/logo/logo.png` — "T" lettermark, keep the shape, colours may be re-graded to the theme.
2) **D2 One app**: budgeting, planner, Pomodoro and gym are modules of a single app with shared capture, widgets and sync — not separate apps.
3) **D3 Platforms**: iOS + iPadOS first (one universal app). Windows later. No Android, no web in v1.
4) **D4 iOS tech**: native SwiftUI, iOS 17+, GRDB/SQLite, WidgetKit, XcodeGen. Reason: widgets and Live Activities require native code; this matches the proven build pipeline.
5) **D5 Build and install**: unsigned IPA built by GitHub Actions (macOS runner), installed with Sideloadly on a free Apple ID. No Mac, no paid developer account, no App Store. Consequences accepted: 7-day re-sign, no push notifications, no iCloud.
6) **D6 Sync**: self-hosted server on Bjorn's Azure VM (Python stdlib + SQLite, deployed `tandem-sync.service`, `server/`), schema-agnostic mutation-log sync, pairing-code device auth, HTTPS via Caddy on the Azure DNS label.
7) **D7 Conflict policy**: last-write-wins for ordinary data; money tables never auto-resolved (review screen); edit beats delete; server keeps 180 days of overwritten/rejected versions.
8) **D8 Single user**: no accounts, no sharing, no monetisation.
9) **D9 Finance source**: manual entry (+ CSV import later). No bank feeds.
10) **D10 Currency**: ZAR only in v1; currency code stored on every amount for the future.
11) **D11 Natural language**: rule-based parser, no AI/LLM. AI is a possible later add-on behind the same `ParseResult` interface.
12) **D12 Windows stack (provisional)**: .NET 8 host + WebView2 + TypeScript UI and a TypeScript port of the core verified by shared fixtures. Confirm when the Windows phase starts.
13) **D13 To-dos**: Eisenhower matrix is the primary organising model; importance is user-set, urgency is derived from dates (default window 2 days) with manual override; Q3 is labelled "Quick".
14) **D14 Pomodoro**: zero-configuration start; plan derived from available time; auto-advancing segments; sessions end on focus; adaptation changes at most one step per day and is visible/resettable.
15) **D15 Gym**: home bodyweight only; ladder-based progression; ratings Easy / Good / Hard / Couldn't finish; engine proposes changes which the user can decline.
16) **D16 Calendars**: Tandem-native events plus a read-only mirror of device calendars through EventKit. No Google/Outlook API integration in v1.
17) **D17 Widgets**: adding items from a widget deep-links to the Capture sheet (iOS does not allow typing in widgets); checking off tasks and starting/pausing focus happen inside the widget.
18) **D18 Design**: direction chosen by Bjorn — "Calm Glass", iOS 26/27 look (`09-design.md` §3). Phone is portrait-only with a bottom tab bar; iPad is a different sidebar layout in both orientations. Mockup-first via `mockup.md`; all styling through tokens.
19) **D19 Code location**: repository outside OneDrive (`C:\dev\tandem`); these plan docs are copied into the repo at M0.
20) **D20 Money maths**: integer minor units; ring fill = proportion spent; transfers excluded from income/spending; scheduled transactions never count until posted.
21) **D21 Budget period**: calendar months. Income has a "Counts for next month's budget" flag (`carry_next`, default ON) so month-end pay funds the next month's allocation (`03-finance.md` §2.12).
22) **D22 App lock**: yes — passcode + biometrics (Face ID on the iPhone, Touch ID on the iPad). Scope defaults to Money only; whole-app lock is a setting (`01-architecture.md` §11).
23) **D23 Notifications**: per-device settings — master switch plus per-category toggles; first-run presets: iPhone all on, iPad Focus boundaries + Bills (`04-planner.md` §7.6).
24) **D24 Fresh start**: ~~nothing is imported~~ SUPERSEDED by D28.
25) **D25 Devices confirmed**: iPhone on iOS 27 (has Dynamic Island and the Action Button), iPad on iPadOS 26 — both satisfy the iOS 17 minimum.
26) **D26 Shortcuts**: Tandem exposes App Intents to the iOS Shortcuts app so Bjorn can assign the Action Button himself (`08-widgets-notifications.md` §7).
27) **D27 Widgets on hold** (2026-11-26, Bjorn): build NO widget features until the signing question is settled — free signing confirmed dead for App Groups (R1), paid developer account ($99/yr) would restore the original design plus push. Widget code may stay in the repo but is excluded from the UI milestone scope; notifications and Live Activities stay in.
28) **D28 Import real data** (2026-11-27, Bjorn — supersedes D24): Bjorn's real data IS imported via the Settings → Data "Export / import pack" mechanism (`DataPack`). Import marks rows `dirty` so they propagate to linked devices through sync.
29) **D29 No habit engine** (2026-11-27, Bjorn): Tandem does NOT get HexPlanner-style habit/routine tracking. Routines stay schema-only (no UI). HexPlanner habits are NOT imported.
30) **D30 Receipt photos → planned** (2026-11-27, Bjorn): moved off the Later list. On-device Vision OCR reads merchant/total/date from a receipt photo; `payee_memory` learns merchant→category (e.g. Checkers → groceries).
31) **D31 Bodyweight/measurements → planned** (2026-11-27, Bjorn): moved off the Later list. New table + a Train surface.
32) **D32 Calendar = one-way pull** (2026-11-27, Bjorn — confirms D16): Tandem only READS external calendars (EventKit covers iCloud/Gmail/Exchange-Teams — whatever the device's Calendar shows). No write-back, no two-way sync. Windows client pulls via its own path later.

## 2. Open questions and their status

1) **Q1 Logo** — ✔ Resolved: `design/logo/logo.png` saved (the "T" mark). Keep shapes, colours may adapt to the theme; brand gradient derived: cyan #18A5FF → violet #8B2FE8.
2) **Q2 Devices** — ✔ Resolved: iPhone iOS 27, iPad iPadOS 26; both ≥ iOS 17. iPhone has Dynamic Island + Action Button (see `08-widgets-notifications.md` §3.4, §7).
3) **Q3 Azure VM** — ◐ Partly resolved. Found: the VM runs **Linux + systemd** and already hosts the Discord bot (`devisin.service` in `/opt/devisin`, deploy notes list public IP `4.221.170.235`, SSH user `azureuser`, key `~/.ssh/devisin_azure` on this PC). Not found: all of ports 22/80/443 were unreachable from this machine on 2026-11-25, so the VM is likely stopped/deallocated, its public IP may have changed, or the NSG blocks this source IP. **Remaining action for Bjorn**: confirm the VM is running and its current public IP, or run `az login` on this PC so agents can check the NSG and DNS read-only. No changes may be made to the VM without Bjorn's explicit confirmation for each change.
4) **Q4 Hostname** — options: (a) an Azure DNS label on the public IP (needs portal or `az` access — cleanest), (b) free IP-based DNS such as `tandem.4.221.170.235.sslip.io` which works with Let's Encrypt immediately with zero admin, (c) a custom domain. Default while undecided: (b); switch to (a)/(c) when access is sorted.
5) **Q5 Workouts** — ✔ Resolved: the program is **designed by the building agents** (`06-gym.md` §7.3 is the baseline to refine); equipment: chair ✔, table ✔, door + towel ✔, wall/floor ✔, **no pull-up bar**; step/anchor off until confirmed.
6) **Q6 Visual direction** — ✔ Resolved: Calm Glass / iOS 26-27 look (`09-design.md` §3); mockup-first per `mockup.md`; iPad gets a genuinely different layout in both orientations.
7) **Q7 Budget style** — ✔ Resolved: bespoke category-limit budgeting with remaining rings, in the spirit of the top budgeting apps (per the product brief). As spec'd in `03-finance.md`.
8) **Q8 Existing data** — ✔ Resolved: **start completely fresh**, nothing imported (D24).
9) **Q9 Pay cycle** — ✔ Resolved: calendar months + "Counts for next month's budget" income flag (D21).
10) **Q10 Notifications across devices** — ✔ Resolved: full per-device settings, presets iPhone-all / iPad-focus-only (D23).
11) **Q11 Sync timing** — ✔ Resolved: stays at M9; app first. Cost note: the sync server shares the existing VM, so incremental cost is a small Node service plus a few MB/month of egress — effectively nil (Azure's free egress tier covers it).
12) **Q12 App lock** — ✔ Resolved: yes, biometrics + passcode, Money-only scope by default (D22).

## 3. Risks

1) **R1 App Group sharing under Sideloadly** — ✔ CONFIRMED 2026-11-26: the signed provisioning profile granted **zero** app groups (verified on-device via `ProvisioningInfo`); no renamed group exists. Free signing cannot share containers. Resolution: widgets on hold per D27; fallback path remains `08-widgets-notifications.md` §6 if free signing stays; paid account restores the original design.
2) **R2 UI cannot be compiled on Windows.** Every UI change needs a CI round-trip. Mitigation: maximise logic in `TandemCore` (testable locally), small views, strict API-availability discipline, fast CI.
3) **R3 Free provisioning limits**: 7-day expiry, App ID quota, possible entitlement restrictions (time-sensitive notifications, Live Activities). Mitigation: verify in M0; the app must degrade gracefully without each of them; data always recoverable from the server/export.
4) **R4 No push**: other devices update only when opened or on background refresh; Live Activity segment changes while suspended are limited. Mitigation: local scheduling on each device; design in `05-focus-pomodoro.md` §6.4.
5) **R5 Clock skew** affects last-write-wins. Mitigation: skew warning; money tables do not rely on LWW.
6) **R6 Scope**: four modules is a lot. Mitigation: strict milestone order; each milestone leaves a usable app; "Later" list is closed without a decision.
7) **R7 GitHub Actions macOS minutes** on a private repo are billed at a multiplier. Mitigation: build iOS only on pushes that touch `ios/` or `core/`, cache SPM, cancel superseded runs.

## 4. Change log for this folder

1) 2026-11-25 — Initial plan set created (documents 00–12).
2) 2026-11-25 — Second pass after Bjorn's answers: logo added; glass direction chosen; pay-cycle carry flag (D21); per-device notifications (D23); lock scope (D22); gym equipment defaults + agent-designed program; Action Button/App Intents + Dynamic Island noted; `mockup.md` added; VM investigated — reachable facts recorded in Q3, SSH still open.
