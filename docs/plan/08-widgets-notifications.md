# 08 — Widgets, Live Activity, Notifications, Deep Links (iOS)

## 1. Platform facts agents must respect

1) Widgets are SwiftUI views rendered from a **timeline**; they are not live apps. They cannot contain text fields, scroll views, or arbitrary gestures.
2) iOS 17 **interactive widgets** allow `Button` and `Toggle` backed by an `AppIntent`. That is the only way to act without opening the app.
3) Therefore: "check off a to-do" and "start/pause the Pomodoro" happen **in the widget** while online (the intent writes through the §6 server endpoints); offline, the same buttons **deep-link into the app** which performs the action locally. "Add a new to-do", "add an expense/income" always open the app **directly on the Capture sheet with the keyboard up** (one tap from widget to typing). This is the fastest flow iOS permits; do not attempt text entry inside a widget.
4) **Confirmed 2026-11-26 (M0): App Groups are NOT granted under free Sideloadly signing** — the embedded provisioning profile contains zero group IDs. There is no shared container; widgets fetch the server snapshot (§6) and cache it in their own container; the app keeps its database in its private container.
5) The app calls `WidgetCenter.shared.reloadAllTimelines()` after any local write that affects widget content and after each sync pull (debounced 1 s); the widget's timeline provider then fetches a fresh snapshot or serves the last cached one.
6) Countdown text uses `Text(timerInterval:countsDown:)` so it ticks without timeline reloads.
7) No push: timelines are built ahead with entries at every known boundary (next event start, focus segment ends, midnight rollover).

## 2. Widget catalogue

Sizes: S = systemSmall, M = systemMedium, L = systemLarge, XL = systemExtraLarge (iPad), plus Lock Screen accessories (`accessoryCircular`, `accessoryRectangular`, `accessoryInline`). All widgets follow `09-design.md` §8 styling and support light/dark and the tinted/accented rendering modes.

### WID-1 Calendar / Agenda

1) **S**: today's date block + next item (title, time, relative "in 25 min").
2) **M**: rolling **8-day strip** (yesterday through 6 days ahead) — weekday letter + day number per column, item dots, today highlighted; below it, today's next 2–3 items (time, colour bar, title). Bjorn asked for at least "yesterday → +6 days" visibility rather than a date-block + list. Tapping a day column opens that day in Plan.
3) **L**: mini month grid (dots on days with items, today highlighted) above today's agenda (up to 6 rows).
4) **XL (iPad)**: 7-day columns with up to 5 items each.
5) Lock Screen rectangular: next item + time. Inline: "Next: Standup 10:00".
6) Items = events, external events, timed tasks, time blocks, workout, bills due — same visibility toggles as the app calendar.
7) Taps: an item → `tandem://plan/item/<id>`; the date block → `tandem://plan/today`; a day in the month grid → `tandem://plan/day/<yyyy-mm-dd>`.
8) Timeline entries: now, each item start and end today, 00:00.

### WID-2 To-dos

1) **M**: header "Today · 3 left" with a **+** button; up to 4 tasks in the standard order (`04-planner.md` §3.4), each row = interactive checkbox (`Toggle` → `ToggleTaskIntent(id)`) + title + quadrant colour tick + due chip.
2) **L**: up to 9 rows, grouped with tiny quadrant headers (Do / Schedule / Quick / Later).
3) **S**: count ring "3 left" + top task title + **+** button (no checkboxes at this size).
4) Configuration (`AppIntentConfiguration`): list source = Today (default) / Do quadrant only / Inbox / a specific project.
5) `ToggleTaskIntent`: opens a writable connection to the shared DB, sets status done/open (materialising a recurring occurrence if needed), marks dirty, reloads timelines. The checked row shows struck-through until the next reload, then drops off. Sync happens on the next app/background run.
6) **+** → `tandem://capture?type=task` (app opens on Capture with keyboard up).
7) Row title tap → `tandem://plan/item/<id>`.
8) Lock Screen circular: remaining count. Rectangular: top 2 tasks.

### WID-3 Pomodoro / Focus

1) **Idle state (S/M)**: "Start focus" button. Subtitle shows what it will focus on and for how long, using the same budget rules as the app (`05-focus-pomodoro.md` §3): the current time block/timed task if one is in progress ("Work · Project A · until 11:00"), otherwise "60 min".
2) **Running (S)**: ring + countdown (timer text) + segment label (Focus 2/4 or Break).
3) **Running (M)**: adds the linked title, segment strip, and buttons Pause/Resume and Skip.
4) Intents: `StartFocusIntent` (conforms to `LiveActivityIntent` so it runs in the app process and can start the Live Activity and schedule notifications without foregrounding), `PauseResumeFocusIntent`, `SkipSegmentIntent`.
5) Timeline entries at every segment boundary of the stored plan so the label flips between Focus and Break on time.
6) Tap elsewhere → `tandem://focus`.
7) Lock Screen circular: countdown ring; rectangular: label + countdown.

### WID-4 Money quick add

1) **S**: two large buttons stacked: "− Expense", "+ Income" → `tandem://capture?type=expense` / `…type=income` (Capture opens with the amount keypad).
2) **M**: the two buttons plus up to 4 **quick tiles** for the most-used expense categories (icon + name) → `tandem://capture?type=expense&category=<id>` (keypad opens with the category already chosen: type amount → Save).
3) Lock Screen circular: "−" glyph → expense capture.

### WID-5 Money overview

1) **S**: "Left this month" amount + thin progress bar (spent vs budget) + "R350/day".
2) **M**: left = spent / budget ring with % in the centre; right = Left, Daily allowance, Income, and pace pill.
3) **L**: M content + top 4 category rings (name, % used) + next 2 upcoming bills.
4) Configuration: account filter (All / one account); "Hide amounts" follows the app privacy setting (`••••`).
5) Tap → `tandem://money/overview`; a category ring → `tandem://money/budget/<categoryId>`.
6) Timeline: now and 00:00.

### WID-6 Train today (SHOULD)

1) **S/M**: today's workout name, est. minutes, "Start" → `tandem://train/start-today`; rest day → "Rest day" + tile shortcut `tandem://train`.

## 3. Live Activity (Focus and workout rest timer)

1) Focus: specified in `05-focus-pomodoro.md` §6.4. Lock Screen layout: segment label, big countdown, linked title, segment strip, buttons Pause / Skip (interactive via the same intents). Dynamic Island: compact leading = segment glyph, trailing = countdown; expanded = full info + buttons.
2) Workout rest timer (SHOULD): shows the rest countdown and next set; ends when the workout is saved.
3) End the activity on session completion with a final "Session complete" state dismissed after 5 minutes.
4) Bjorn's iPhone has a **Dynamic Island**: the Focus activity must render compact/minimal/expanded Island layouts. Bjorn would also like other alerts ("it's time for this") to appear there; that requires remotely started Live Activities via push notifications, unavailable under free signing — listed under Later (needs a paid developer account or APNs keys).

## 4. Notifications (local only)

### 4.1 Categories and actions

1) `FOCUS_BREAK_START`: actions "Skip break". `FOCUS_START`: "Pause". `FOCUS_DONE`: "Mark task done", "Go again".
2) `BLOCK_START`: "Start focus".
3) `TASK_DUE`: "Done", "Snooze 1 h", "Tomorrow".
4) `EVENT_ALERT`: none.
5) `BILL_DUE`: "Mark paid" (opens the prefilled form), "Snooze 1 day".
6) `BUDGET_ALERT`: none. `WORKOUT_REMINDER`: "Start", "Skip today". `REST_DONE`: none. `DAILY_BRIEFING`: none.
7) Action handlers that only change data run in the background (`UNNotificationAction` without foreground option) and write through the repositories.

### 4.2 Scheduling rules

1) A single `NotificationScheduler` in `TandemData` owns all pending requests. It is **idempotent**: `reschedule()` computes the desired set for the next 7 days from the database, diffs it against pending requests by identifier (`<kind>:<record id>:<occurrence date>`), and adds/removes the difference.
2) Called after: any write to items/rules/program/settings, each sync pull, app foreground, background refresh, time zone change, day change.
3) iOS limit is 64 pending notifications: keep the soonest 60; focus-session boundaries always have priority.
4) Quiet hours (setting, default 21:30–06:00): non-critical notifications scheduled inside quiet hours are delivered at quiet-hours end, except event alerts, focus boundaries and rest timers (always on time).
5) Per-device scope setting (All / Focus only / None) from `04-planner.md` §7.6 is applied here.
6) Permission is requested at the first moment of need (first reminder set, first focus start), with a pre-prompt explaining why. If denied, show a non-blocking banner in Settings → Notifications with a link to iOS Settings.
7) Use `interruptionLevel = .timeSensitive` for focus boundaries and rest timers if the entitlement works under free signing; otherwise default `.active` (verify in M0).

## 5. Deep links (`tandem://`)

1) `tandem://home`
2) `tandem://capture?type=expense|income|transfer|task|event|block[&category=<id>][&text=<urlencoded>]`
3) `tandem://plan/today`, `tandem://plan/day/<date>`, `tandem://plan/matrix`, `tandem://plan/inbox`, `tandem://plan/item/<id>`
4) `tandem://focus` (open timer), `tandem://focus/start[?item=<id>]`
5) `tandem://money/overview`, `tandem://money/transactions[?date=<date>|category=<id>]`, `tandem://money/budget/<categoryId>`, `tandem://money/scheduled/<id>`
6) `tandem://train`, `tandem://train/start-today`, `tandem://train/tile/<area>`
7) `tandem://settings/sync`
8) One `DeepLinkRouter` parses URLs into a `Route` enum (in `Shared`, unit-testable in Core as pure parsing). If the app is locked, the route is held and applied after unlock. Unknown links open Home.

## 6. Risk R1 fallback — if App Groups do not work under Sideloadly

Decide at M0. If the widget extension cannot share a container with the app:

1) **Reads**: the widget fetches `GET /v1/widget/snapshot` from the sync server inside its timeline provider (widgets may perform short network requests) and caches the last response in its own container. The server builds the snapshot from the record store using a small server-side port of the needed queries (today's items, task order, month money totals, focus session) — spec the JSON as `WidgetSnapshot` in `Shared`. The device token is shared with the extension via a Keychain access group if available; otherwise the widget is paired separately the first time through a configuration parameter (paste a widget token generated in Settings → Sync).
2) **Writes** (toggle task, start focus): intents call small server endpoints (`POST /v1/widget/toggle-task`, `/start-focus`) that write through the same record store with a server-side device id; the app receives them on its next pull. Offline → the button deep-links into the app instead.
3) This fallback costs offline capability for widgets only; the app is unaffected. Do not build it unless M0 fails.

## 7. App Intents, Shortcuts and the Action Button

1) Every widget intent is an `AppIntent` and is exposed to the Shortcuts app via a single `AppShortcutsProvider` with natural phrases:
   1) "Add expense" (optional parameter: category entity) — opens Capture on the keypad.
   2) "Add income" — opens Capture.
   3) "Add task" (optional parameter: title) — opens Capture prefilled; with a title it saves directly if confidence is high.
   4) "Start focus", "Pause or resume focus".
   5) "Complete next to-do" — completes the top task by the standard order.
   6) "Start today's workout".
2) Data intents run in the background and finish in under 2 seconds; open-style intents foreground the app on the right sheet.
3) **Action Button**: Bjorn's iPhone has one; he assigns it himself (Settings → Action Button → Shortcut → the Tandem action). Settings → About contains an "iOS tips" page documenting this and the Lock Screen widget setup. Keep intent count small so the list stays clean.
4) Siri/voice phrases are not advertised in v1.

## 8. Acceptance checks (WID-A)

1) Checking a task in the widget marks it done in the app without opening the app, and it disappears from the widget.
2) Widget **+** lands on Capture with the keyboard up in one tap; the money quick-add tile lands on the keypad with the category chosen.
3) Start focus from the widget begins a session (Live Activity appears, notifications scheduled) without the app coming to the foreground.
4) The focus widget flips Focus ↔ Break at the right time with the app closed.
5) Money overview numbers equal Money → Overview for the same month.
6) Calendar widget rolls over correctly at midnight and at each event boundary.
7) After a sync pull that brought changes from another device, widgets show the new data within a few seconds of the app running.
8) Each notification action performs its effect; no duplicate notifications after repeated `reschedule()` calls.
9) The Tandem actions appear in the Shortcuts app and work when assigned to the Action Button (verified on-device per §7.3).
