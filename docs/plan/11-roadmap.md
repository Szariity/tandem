# 11 — Roadmap, Milestones, Definition of Done

Build strictly in this order. Each milestone ends with a sideloaded build on Bjorn's iPhone and iPad and his sign-off on the manual checklist. Do not start a milestone before the previous one is signed off, except where "parallel" is stated.

## Definition of done (every milestone)

1) All listed requirement IDs implemented; `swift test` for `core/` green locally (Windows) and in CI; iOS CI build green; server tests green when the server was touched.
2) New business logic lives in `TandemCore` with tests; fixtures updated.
3) Database changes are GRDB migrations (never edit an old migration).
4) Manual checklist for the milestone executed on device; results noted in `docs/CHANGELOG.md`.
5) `AGENTS.md` updated with any new commands, pinned versions and pitfalls.
6) No hard-coded colours/sizes outside the token layer; no business logic in views.
7) Empty, loading and error states exist for every new screen; VoiceOver labels present.

## M0 — Pipeline and risk spike (do first; small)

Goal: prove the hard platform assumptions before writing features.

1) Create repo `C:\dev\tandem` (outside OneDrive), GitHub private remote, layout from `01-architecture.md` §4, copy these docs to `docs/plan/`.
2) `core/`: empty `TandemCore` package with one test; `swift test` passes on Windows.
3) `ios/`: XcodeGen project with app target + widget extension + App Group entitlements + GRDB via SPM. App: one screen with a counter stored in a GRDB database in the App Group container. Widget: shows the counter, has an interactive button (`AppIntent`) that increments it. A "Start test timer" button starts a Live Activity with a 2-minute countdown and schedules a local notification with an action button.
4) CI workflows (`ios.yml`, `core.yml`) producing the unsigned `Tandem.ipa`.
5) Sideload with Sideloadly (free Apple ID) to iPhone and iPad.
6) **Verify and record in `AGENTS.md` and `12-decisions-and-open-questions.md`**:
   1) R1: widget extension installs and runs; app and widget share the App Group database (counter matches both ways).
   2) Interactive widget button works.
   3) Live Activity appears and counts down on the Lock Screen; behaviour at stale date.
   4) Local notification with action button works; time-sensitive level works or not.
   5) `BGAppRefreshTask` fires at least once in 24 h.
   6) Keychain item survives a Sideloadly re-sign/refresh; database survives a refresh (and what happens after a 7-day expiry + reinstall).
   7) Exact Sideloadly settings used.
7) If R1 fails → adopt the fallback in `08-widgets-notifications.md` §6 and note it as a decision before M6.

## M1 — Design mockups (parallel with M2)

1) Build the HTML mockup pack specified in `plan/mockup.md` (direction is fixed: Calm Glass, `09-design.md` §3): every key screen for iPhone portrait and iPad (portrait + landscape) plus the widget set.
2) Bjorn reviews on his devices and iterates until approved; then finalise `09-design.md` §4 values, write `design/tokens.json`, integrate `design/logo/logo.png` and generate the app icon.
3) Exit: `design/mockups/` exists, is approved, and tokens are marked final.

## M2 — Foundation: core primitives, database, shell

1) `TandemCore`: `Money`, `LocalDate`/`LocalTime`/`YearMonth`, formatting (ZAR), `Recurrence` engine, UUIDv5 helper, `taskOrder`, deep-link `Route` parsing — all with tests.
2) `TandemData`: database setup in the App Group container, migration 1 with **all tables from all module docs** (create the full schema now so sync payloads are stable), base repository with soft-delete/dirty/updated_at handling, seed data (finance categories/accounts, projects, gym seed).
3) App shell: tab bar / sidebar navigation, token layer + core components (`TDCard`, buttons, chips, toast, sheets), Settings skeleton (appearance, locale, about with build number), passcode/Face ID lock, full JSON export/import of the local database.
4) Checklist: app launches on both devices, navigation works in both size classes, theme switching works, export file round-trips through import on a fresh install.

## M3 — Money core

1) Requirements FIN-1…FIN-5, FIN-8, FIN-9; screens §3.1 (without calendar/top-categories charts → simple versions allowed), §3.2, §3.3, §3.4 (Remaining + basic limit editing), §3.6, §3.7 Categories; calculations §2.1–2.9 and §2.11; category suggestion §5; undo toasts.
2) Checklist = `03-finance.md` §11 items 1, 3, 5, 6, 7.

## M4 — Plan core

1) PLN-1, PLN-2, PLN-3; screens Today (timeline + agenda panel + drag to schedule/move/resize), Matrix (with drag), Inbox + smart lists, Projects, task/event/block forms, recurrence picker, subtasks; calendar Week and Month views; local notifications for tasks/events/blocks via `NotificationScheduler`.
2) Checklist = `04-planner.md` §10 items 1–5, 7, 9.

## M5 — Focus

1) All of `05-focus-pomodoro.md`: planner + adaptation in Core (vectors), timer engine (timestamp-based), full-screen timer, mini-bar, boundary notifications with actions, Live Activity, stats, settings, Start focus entry points on tasks/blocks/events/projects/Home.
2) Checklist = `05-focus-pomodoro.md` §10.

## M6 — Capture (natural language) and widgets

1) `07-natural-language.md` complete with ≥ 150 fixture cases; Capture sheet with live highlighting and chips; Inbox quick-add uses the parser.
2) Widgets WID-1…WID-5 (and WID-6 if time), deep-link router, widget reload hooks.
3) Checklist = `07-natural-language.md` §8 and `08-widgets-notifications.md` §7.

## M7 — Train

1) All of `06-gym.md`: seed ladders, engine in Core with scenarios, Today, tiles + generator, workout player with rest timer and resume, finish screen with decisions, Library, Program editor, History, JSON import, planner integration, reminders.
2) Bjorn supplies his real workouts (OPEN Q5) → imported as the active program.
3) Checklist = `06-gym.md` §10.

## M8 — Money depth

1) Daily spending calendar, Insights (all cards), projection, recurring rules + scheduled transactions + bills on the planner timeline + reminders, budget alerts, rollover, Allocation view, CSV export, CSV import (SHOULD), device-calendar mirror (PLN-4), routines (`04-planner.md` §4.6), daily briefing.
2) Checklist = `03-finance.md` §11 items 2, 4, 8 and `04-planner.md` §10 item 8.

## M9 — Sync

1) Server (`02-sync-and-server.md` §3) deployed on the Azure VM (the VM that hosts the Discord bot; access/NSG must be re-verified first — see `12-decisions-and-open-questions.md` Q3) behind Caddy with HTTPS, backups, pairing CLI.
2) iOS sync client (§4), conflict handling and review UI (§5), status UI, device management, full resync, `external_event` snapshot.
3) Tests SYN-T 1–8 automated (server tests + client tests against a fake server).
4) Checklist: pair iPhone and iPad; an expense added on one appears on the other within seconds while both are open; offline edits on both converge; a deliberate transaction conflict shows the review screen; delete the app, reinstall, pair → all data returns; widgets refresh after pull; a running focus session shows on the other device.

Note on ordering: the full schema, sync columns, deterministic IDs and soft deletes exist from M2, so sync in M9 is additive. If Bjorn wants two-device use earlier, M9 may be pulled forward to directly after M3 without rework (the server is schema-agnostic).

## M10 — Polish and hardening

1) Performance pass (10 000 transactions, 2 000 tasks), accessibility pass (`09-design.md` §9), motion/haptics pass, empty states, onboarding (first-run: currency/week start, default account, optional Train calibration, pairing prompt), Home card customisation, notification quiet hours.
2) Backup verification: restore a server backup into a scratch server and pair a device.

## M11 — Windows client

See `10-windows.md`. Expanded spec to be written at that point.

## Later (unscheduled; do not build without a decision)

1) AI-assisted capture on top of the rule parser. 2) Receipt photos. 3) Savings goals. 4) Two-way calendar sync. 5) Habit tracking beyond routines. 6) Bodyweight/measurement log. 7) Exercise illustrations/animations. 8) Remotely started Live Activities and push notifications (needs a paid developer account / APNs). 9) PDF reports. 10) Windows 11 widget board provider.
