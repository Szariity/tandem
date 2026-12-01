# Tandem — phone layout simplification (implementation spec)

You are implementing a **phone-only** navigation and visual simplification of the
Tandem iOS app. The visual reference is `design/phone-old-vs-new.html`. Open it
in a browser: each tab shows OLD vs NEW for one screen, with notes.

**Goal:** the phone should feel calm and quick in the hand. Do this by layering
navigation (drill-down) instead of showing every destination at once.
**Hard rule: nothing may be removed.** Every screen, field, input path and piece
of information that exists today must still be reachable on the phone.

---

## 0. Ground rules (read before touching code)

1) **Phone only.** Every change is gated on `horizontalSizeClass == .compact`.
   The iPad layout (`.regular`: sidebar plus the current sub-tab chips) must
   behave exactly as it does today. If a view is shared, branch on size class;
   don't fork whole files.
2) **Information parity.** Before deleting any UI element, confirm its
   information or action exists elsewhere on the phone after your change. The
   parity table in §7 is the checklist, and you must satisfy every row.
3) **No new dependencies.** SwiftUI + iOS 17 APIs only. The project already
   uses GRDB and TandemCore. Don't add packages.
4) **Don't touch business logic.** No changes to `core/` (TandemCore), the
   repositories in `ios/Tandem/Data/`, `SyncEngine`, or the stores' data
   methods. This is a view-layer task. Adding small read-only computed
   properties to a store for counts is fine.
5) **Match existing style.** Use the existing theme tokens (`TDC.*` colours,
   `.tdCard()`, `.tdGlass(...)`, `TDChip`, `MicroLabel`, `TDHaptics.tick()` /
   `.thunk()`, `.buttonStyle(.tdPressable)`). Don't hard-code new colours.
6) **Don't add or remove code comments** unless they describe code you
   changed.
7) **No Xcode locally.** The build is CI-only (see §8). Code must compile on
   the first push as often as possible, so double-check signatures, argument
   order and labels.

---

## 1. Repo orientation

| Area | File |
|---|---|
| App shell, phone tab bar, `+` button, iPad sidebar, `NavBus`, `FocusMiniPill` | `ios/Tandem/Shell/AppShell.swift` |
| Home | `ios/Tandem/Modules/HomeView.swift` |
| Settings (opened from Home's gear on phone) | `ios/Tandem/Modules/ModuleViews.swift` (`SettingsView`) |
| Plan root + `PlanSub` enum | `ios/Tandem/Plan/PlanRootView.swift` |
| Plan sub-views | `PlanTodayView.swift`, `PlanMatrixView.swift`, `PlanLists.swift` (`PlanInboxView`, `PlanProjectsView`), `PlanCalendarView.swift`, `PlanTimeline.swift` |
| Money root + `MoneySub` enum + −Expense/+Income pill | `ios/Tandem/Money/MoneyRootView.swift` |
| Money sub-views | `MoneyOverviewView.swift`, `MoneyTransactionsView.swift`, `MoneyBudgetsView.swift`, `MoneyInsightsView.swift`, `MoneyDepth.swift` (`MoneyAccountsView`, `MoneyMoreView`) |
| Train root (`TrainRootView`, `TrainSub`), Today, tiles, player | `ios/Tandem/Train/TrainViews.swift` |
| Train body/measurements | `ios/Tandem/Train/TrainBodyView.swift` |
| Stores (read-only for you) | `PlanStore`, `MoneyStore`, `TrainStore`, `FocusStore` |
| Theme / components | `ios/Tandem/Theme/TDTheme.swift`, `TDComponents.swift` |

**Current phone structure:**
1) `RootView.phoneLayout` (AppShell) is a ZStack of `moduleContent`, a floating
   glass tab bar (Home, Plan, [+], Money, Train) and the `captureButton`.
   Tap `+` opens the capture sheet. Holding it (0.25s, custom `tapOrHold`
   gesture) opens voice capture, or the receipt scanner when on Money.
   **Don't touch the `+` gesture code.** It was tuned through several rounds
   of on-device testing.
2) Plan, Money and Train each render a horizontal `TDChip` strip at the top
   (5, 6 and 5 chips) and `switch sub { ... }` beneath it.
3) Money adds a floating "− Expense | + Income" pill above the tab bar.
4) Train adds a floating "Return to workout" pill when
   `store.session != nil && !showPlayer`.
5) `FocusMiniPill` (top-right overlay in AppShell, around line 57) shows a
   running focus session.
6) `NavBus` deep links: the iPad sidebar calls `navBus.go(module, "SubName")`
   and each root `consumeLink()`s it by matching `PlanSub(rawValue:)` etc.
   **Keep this working.** Home also routes into modules via `goTo`.

---

## 2. Task A — drill-down navigation for Plan, Money, Train (phone)

Replace the horizontal chip strip with **a root overview page and pushed
detail screens** (`NavigationStack` + `NavigationLink`/`navigationDestination`).

**Shared requirements:**
1) Wrap each module root's phone branch in its own `NavigationStack`. Hide the
   system nav bar on the root page (use the custom large title shown in the
   mockup). On pushed pages, show the standard back button / edge-swipe-back.
   An inline title is fine.
2) **Re-tapping the active tab pops to root** (standard iOS). Implement this in
   `tabButton` (AppShell): if `module == m` already, signal that module to
   reset its navigation path. One way is a `NavBus` counter or a
   `popToRoot: TDModule?` field the root observes. Keep it simple.
3) **Deep links still work.** A `NavBus` link on phone should push the
   matching detail page (or show the root for "Today"/"Overview"). Keep the
   `PlanSub` / `MoneySub` / `TrainSub` enums as the vocabulary.
4) Pushed detail pages are **the existing sub-views, unchanged**
   (`PlanMatrixView`, `MoneyTransactionsView`, …). Don't rebuild them.
5) Root-page drill rows use a **plain grouped list style** (see Task D):
   icon badge, title, right-aligned live detail text, chevron. Each detail must
   be real data from the stores, not placeholder text.
6) The bottom tab bar and `+` stay visible on pushed pages. Make sure content
   on pushed pages still has enough bottom padding to clear the floating
   chrome (existing views use ~`.padding(.bottom, 110–150)`).

**Plan (phone):**
1) Root = today's content. Reuse `PlanTodayView` as the top of the root. Add
   a **Day / Month** segmented toggle in the header. Month shows
   `PlanCalendarView` inline. That's the same data at a different zoom, so it
   isn't a push.
2) Below today's tasks, add an "ORGANISE" section with rows:
   1) **Matrix**, detail = count of open tasks.
   2) **To Sort**, detail = `plan.inbox.count`.
   3) **Projects**, detail = `plan.projects.count`.
   Each pushes the existing view.
3) Optional, only if trivial and safe: collapse empty hour rows in the phone
   timeline. If it's not trivial, skip it and note it in the PR.

**Money (phone):**
1) Root = month header (keep the existing month switching) + the "left this
   month" summary card (the one remaining glass/tinted card) + an UPCOMING
   section (bills with their existing Mark-paid action) + a "MONEY" row group
   + the calendar.
2) Rows (detail text in brackets):
   1) **Transactions** [count for the selected month].
   2) **Budgets** [e.g. "2 over" if any budget line is over, else blank].
   3) **Insights**.
   4) **Accounts** [account count].
   5) **Recurring & categories**. This pushes the existing `MoneyMoreView`,
      which already lists categories and recurring items. The row replaces the
      "More" chip.
3) Tapping a calendar day must still filter Transactions. Today it sets
   `store.dayFilter` and switches `sub = .transactions`. On phone, set the
   filter and **push** Transactions.
4) Remove the **"− Expense | + Income" floating pill on phone only** (keep it
   on iPad). See the parity table for where income entry lives.

**Train (phone):**
1) Root = header "Train" with the week dots compacted into the header row,
   the Today/program card (tinted, keeps "Start workout"), the "QUICK SESSION"
   tiles grid (unchanged behaviour), then a "YOUR TRAINING" row group:
   1) **Library** [ladder count].
   2) **Program** [e.g. "3 days/wk", from `store.programDays` with a template].
   3) **Body** [latest weight if available via `MeasureStore`, else blank].
   4) **History** [date of last completed session, from `store.recent()`].
2) The "Recent" card moves into History, which already shows sessions. Don't
   lose it: the History row's detail shows the last session date, and the
   History page lists them.
3) Keep `.fullScreenCover` for the player and the `wantsPlayer` / `consumeLink`
   handling exactly as they are.

**Acceptance:**
1) No horizontal chip strips on any phone module root.
2) All 16 sub-destinations are reachable on the phone.
3) The edge-swipe back works.
4) Re-tapping the tab returns to root.
5) The iPad is unchanged.

---

## 3. Task B — single "now playing" bar (phone)

Replace the Train "Return to workout" pill, and on phone the top-right
`FocusMiniPill`, with **one slim bar** pinned just above the tab bar, visible
on every tab.

1) Show it when `train.session != nil` (and the player isn't open) **or**
   `focus.running`. If both are active, show the workout and add a small focus
   indicator, or stack two compact rows. Keep it to one row if you can.
2) Workout row content: train-coloured pip, session title,
   "exercise X of Y", elapsed time, chevron. Tap opens the player. Use the
   existing mechanism: set `train.wantsPlayer = true` and switch to the Train
   tab, or present the player directly if that's cleaner. Don't break the
   current Train-tab behaviour.
3) Focus row: focus-coloured pip, session title, time left (reuse whatever
   `FocusMiniPill` computes), chevron. Tap sets `focus.showTimer = true`.
4) Position: about 8pt above the tab bar, with the same horizontal margins as
   the tab bar, glass background, ~40pt tall. It must render **above** content
   and **not** cover the `+` button's touch area.
5) iPad: keep the current `FocusMiniPill` and the Train pill behaviour
   unchanged.

**Acceptance:** start a workout, minimise it, switch tabs, and the bar stays
on every tab. Tapping it reopens the workout. The same applies to a focus
session.

---

## 4. Task C — Home simplification (phone)

1) **Remove the glance chip row on phone**, but first move each chip's
   information (parity is required):
   1) "N to-do left" and "N overdue" go into the to-do section header, e.g.
      "TO-DO · 4 LEFT · 1 OVERDUE", with the overdue part in `TDC.q1`.
   2) "Xm focused / no focus yet" goes into the hero's bottom line.
   3) "R spent today" becomes the first line of the Money section.
2) The hero (Now / Up next + Focus button) stays as the **only** tinted glass
   card at the top. Keep its behaviour.
3) Convert the other cards to the **plain grouped list style** (Task D):
   1) **To-do:** up to 3 rows, circle to complete, row tap opens the item
      (`openItem(ItemFormRequest(editing:))`), plus a "+N more ›" row that
      goes to Plan. Remove the per-row edit buttons, since tapping the row
      edits. Overdue items get a red circle and a relative date.
   2) **Today (schedule):** timed items. The program workout shows as a row
      ("Gym · Push day"); tapping it goes to Train. This replaces the separate
      Train card **only if** the Train card shows nothing else. Check
      `trainCard(_:)` and keep any extra information it shows.
   3) **Money:** "R spent today" + "R left" row, then upcoming bills with their
      existing Pay action (moved from Needs attention).
   4) **Needs attention:** whatever remains (to-sort count with triage, etc.).
4) **Arrange mode and hide still work** with the new sections. The card ids
   (`todos`, `schedule`, `money`, `train`, `attention`) and
   `@AppStorage("td_home_order")` / `td_home_hidden` must keep working. If you
   merge Train into the schedule section, keep the `train` id valid. Making it
   a no-op that renders nothing on phone is acceptable, but don't break saved
   orders.
5) Pull-to-refresh (`.refreshable { await sync.cycleAndWait() }`) stays.
6) The gear (Settings) button in the header stays.

---

## 5. Task D — visual hierarchy (phone)

1) Add a small reusable component, e.g. `TDGroup` (section container) and
   `TDRow` (icon badge, title, detail, chevron, optional trailing action), in
   `TDComponents.swift`.
2) Style: section label in `MicroLabel` style above the group. Group background
   is a very subtle fill (roughly `TDC.surfaceFill` at reduced opacity, no
   heavy glass blur), ~16pt corner radius, hairline dividers between rows
   (`TDC.hairline`), row padding ~11–12pt.
3) Keep glass (`.tdGlass` / `.tdCard`) only for: the tab bar, the now-playing
   bar, the `+` button, and the one hero/summary card per root page.
4) The app must look right in both light and dark mode. Use the theme tokens.
   The user runs iPadOS in clear/tinted glass mode, so test contrast in your
   head for both.

---

## 6. Things that MUST NOT change

1) The `+` button gesture (`tapOrHold`) and its timings.
2) The voice overlay and the receipt scan flow.
3) Any iPad (`.regular`) layout.
4) Store, repository, sync and core logic.
5) Item, transaction and workout forms and the player screen (they're pushed
   or presented as-is).
6) Home arrange-mode drag logic (`cardGesture`, `targetIndex`, `cardOffset`,
   `commitDrop`). It was just rewritten to fix jitter. You may restyle what
   each card renders, but don't rewrite the drag mechanics.

---

## 7. Parity checklist (every row must be true after your change)

| Today (phone) | After |
|---|---|
| Plan chips: Today, Matrix, To Sort, Calendar, Projects | Today = root, Calendar = Month toggle, others = rows |
| Money chips: Overview, Transactions, Budgets, Insights, Accounts, More | Overview = root, others = rows ("More" → "Recurring & categories") |
| Train chips: Today, Library, Program, Body, History | Today = root, others = rows |
| Money "− Expense" pill | `+` tap on the Money tab (already opens an expense) |
| Money "+ Income" pill | `+` → capture sheet: type "+500 salary" or swipe the type selector to Income. **Also add an "Income" action** somewhere one tap from the Money root (e.g. a small "+ Income" text button in the summary card) so income keeps a direct path. |
| Calendar day tap → filtered transactions | Still works (pushes Transactions with `dayFilter`) |
| Home chip: to-dos left / overdue | To-do section header |
| Home chip: focus today | Hero bottom line |
| Home chip: spent today | Money section first row |
| Home to-do card "+ Add" | `+` button (global). Optional: a small "+" in the to-do section header. Keep it if it's cheap. |
| Home Train card "Start" | Schedule gym row → Train → Start (2 taps, accepted) |
| Train "Recent" card | History row detail + History page |
| "Return to workout" pill | Now-playing bar |
| Top-right FocusMiniPill (phone) | Now-playing bar |
| Sidebar/NavBus deep links | Still route on phone (push the detail) |
| Home arrange / hide / order persistence | Unchanged |

---

## 8. Build and verify (CI only; there is no local Xcode)

1) If you change `ios/project.yml`, regenerate with `xcodegen`. You shouldn't
   need to: new files under `ios/Tandem/` are picked up by the existing globs.
   Check `project.yml` if unsure.
2) Push to `main` (or open a PR). The `.github/workflows/ios.yml` workflow
   builds an unsigned IPA, and `core.yml` runs `swift test`.
   1) Watch it: `gh run watch <id> --exit-status`.
   2) On failure: `gh run view <id> --log-failed | grep "error:"`.
   3) Download it: `gh run download <id> -n Tandem-ipa -D dist/` (delete
      `dist/Tandem.ipa` first; there's no clobber flag).
3) Keep each push compilable. Prefer a few medium commits (A, B, C, D) over
   one giant one, so a failure is easy to isolate.

---

## 9. Known pitfalls in this codebase (learned the hard way)

1) **Gestures vs ScrollView.** Any always-on `highPriorityGesture` or long-press
   on rows inside a ScrollView kills scrolling. Don't add drag or long-press
   gestures to list rows. Use `Button` or `NavigationLink`, plus
   `.contextMenu` if needed.
2) **`.sheet` is deferred while a gesture is active**, which is why voice
   capture is an overlay, not a sheet. Don't convert overlays to sheets.
3) **`dismiss()` does nothing inside overlays.** Views embedded in overlays take
   an `onClose:` closure (see `CaptureSheet`). Preserve that pattern.
4) **`PreferenceKey.reduce` signature** is
   `reduce(value: inout T, nextValue: () -> T)`.
5) **`NSRegularExpression` is ICU**: `\x{00A0}`, not `\u{00A0}`. This is only
   relevant if you touch any regex, which you shouldn't need to.
6) **Custom init argument order matters.** When you add parameters to a view's
   `init`, every call site must pass them in declaration order.
7) **Tuple `append`** needs double parentheses: `out.append((label, color))`.
8) **Tap targets:** wrap custom row content in `.contentShape(Rectangle())` so
   the whole row is tappable, not just the text. Users have reported missed
   taps.

---

## 10. Deliverables

1) Code changes for Tasks A–D, phone-gated.
2) A green `ios` and `core` CI run.
3) A short PR or commit description covering:
   1) What moved where (mirror §7).
   2) Anything you skipped (e.g. collapsing empty timeline hours) and why.
   3) A device test checklist for the user to run on iPhone, then iPad, to
      confirm the iPad is unchanged:
      1) Every row in §7.
      2) Tab re-tap pops to root.
      3) Edge-swipe back.
      4) Now-playing bar across tabs.
      5) Home arrange still works.
      6) Pull-to-refresh.
