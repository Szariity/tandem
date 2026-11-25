# 00 — Tandem Overview (umbrella)

## 1. What Tandem is

One personal app with four working modules and one shared shell:

1) **Money** — manual-entry budgeting: accounts, income/expenses/transfers, category budgets, remaining rings, insights, recurring bills.
2) **Plan** — to-dos organised with the **Eisenhower matrix**, calendar, recurring time blocks, routines.
3) **Focus** — an adaptive Pomodoro timer launched in one tap from any task or time block. It plans focus/break segments automatically from the time available. It is part of Plan in the navigation but is specified separately.
4) **Train** — a home, bodyweight workout coach: today's workout, pick-a-focus tiles (Chest, Legs, Core …), set logging, difficulty feedback, and automatic progression/regression.
5) **Shell** — Home dashboard, global quick-add with natural-language entry, widgets, notifications, settings, sync.

Tandem is a **single-user personal app** for Bjorn. It is not a commercial product: no sign-up flow, no monetisation, no App Store review, no multi-tenant concerns. Do not add them.

The name: money, time and body pulling together — in tandem.

## 2. Users and devices

1) One user. Devices: iPhone, iPad (phase 1), Windows PC (later phase).
2) Data must be identical on all devices via the Tandem sync server on Bjorn's Azure VM (`02-sync-and-server.md`).
3) The app MUST be fully usable offline; sync catches up later.
4) Locale defaults: currency **ZAR** (symbol `R`, e.g. `R7,000.00`), time zone `Africa/Johannesburg`, 24-hour time, week starts **Monday**, date format `d MMM yyyy`. All are settings.

## 3. Scope

### 3.1 In scope (v1 = milestones M0–M9 in `11-roadmap.md`)

1) Money: accounts, categories, transactions (expense/income/transfer), monthly category budgets, remaining rings, daily allowance, spending charts, daily spending calendar, recurring/scheduled transactions, CSV export.
2) Plan: inbox, tasks with urgent/important flags, Eisenhower matrix view, Today timeline, week and month calendar, native Tandem events, read-only mirror of device calendars (EventKit), recurring tasks/time blocks, projects, subtasks.
3) Focus: adaptive session planner, automatic segment advance, Live Activity, history and stats.
4) Train: exercise library with progression ladders, weekly program, focus tiles, session logging, difficulty rating, adaptive engine, history.
5) Natural-language capture for transactions, tasks, events, time blocks and workouts — deterministic rules, no AI service.
6) Widgets: calendar, to-dos, Pomodoro, quick add money, money overview (plus train-today as SHOULD).
7) Sync server + iOS sync client.
8) Passcode/biometric lock, data portability (full JSON export/import **and per-module packs**: plan, recurring items, budgets, workouts), demo-data seed, selective erase.
9) Onboarding (data choice → basics → notifications → lock) and a ⌘K command palette (iPad-first, search icon on phone).

### 3.2 Explicitly out of scope (do not build)

1) Bank feeds / bank aggregation. Manual entry and CSV only.
2) Multi-user, sharing, household budgets, collaboration, invitees.
3) AI/LLM features of any kind in v1.
4) Android, web app.
5) Multi-currency conversion. Each account has a currency code stored, but v1 assumes one currency everywhere.
6) Two-way calendar sync with Google/Outlook APIs. v1 reads the device's calendars through EventKit (read-only mirror) and writes only Tandem-native events.
7) App Store / TestFlight distribution, push notifications (APNs), iCloud/CloudKit, HealthKit — unavailable with free provisioning (see `01-architecture.md` §3).
8) Gym equipment workouts, nutrition, body measurements (bodyweight log is LATER).
9) PDF reports, receipt attachments (LATER).

## 4. Navigation (information architecture)

Identical structure on all platforms. Phone = bottom tab bar; iPad/Windows = sidebar.

1) **Home** — dashboard cards (configurable).
2) **Plan** — sub-views: Today, Matrix, Inbox, Calendar, Projects, Routines.
3) **(+) Add** — centre button, opens the Capture sheet (natural-language field + type chips). Not a destination.
4) **Money** — sub-views: Overview, Transactions, Budgets, Insights, Accounts. (Categories, Recurring live under a Money "More" menu.)
5) **Train** — sub-views: Today, Library, Program, History.
6) **Settings** — reached from the avatar/gear on Home (phone) or bottom of the sidebar (iPad/Windows).
7) **Focus** — no tab. It appears as (a) a full-screen timer when a session is running, (b) a persistent mini-bar above the tab bar while a session is active and the user navigates elsewhere, (c) a "Focus" card on Home and stats screen under Plan → Today → focus chip.

Full screen inventory lives in each module doc and layouts in `09-design.md`.

## 5. How the modules connect (cross-module behaviour)

1) **One timeline.** Plan → Today timeline shows: Tandem events, mirrored device-calendar events, timed tasks, time blocks, routines, today's scheduled workout (as a block with a "Start workout" button), and bills due today (as all-day chips with "Mark paid").
2) **One capture.** The Capture sheet accepts any sentence and routes it to the correct module (`07-natural-language.md`).
3) **Focus from anything timed.** Any task, time block or event row has a "Start focus" action (`05-focus-pomodoro.md`). Focus time is logged back against the task/project.
4) **Workouts are plannable.** A program day creates a virtual planner item; completing the workout marks it done. Moving it on the timeline changes that day's scheduled time only.
5) **Bills are plannable.** A scheduled transaction appears in the calendar on its due date. "Mark paid" posts the real transaction.
6) **Home** pulls a summary from each module; it never has its own data.
7) **Shared primitives** (defined once in `TandemCore`, used everywhere): Money, LocalDate/LocalTime handling, RecurrenceRule, Reminder, Tag, colour/icon tokens.

## 6. Home dashboard

Cards, default order (user can reorder/hide in Settings → Home):

1) Header: greeting, date, sync status dot, settings button.
2) **Now / Next**: current or next timeline item with countdown; if it is focusable, a "Start focus" button; if a focus session is running, the live timer.
3) **Today's to-dos**: up to 5 tasks ordered Q1→Q4 (see `04-planner.md` §3), checkable inline, "+ Add" row.
4) **Money snapshot**: spent this month vs budget (progress bar), left to spend, daily allowance, two buttons: "− Expense", "+ Income".
5) **Train today**: today's workout name + estimated duration + "Start"; or "Rest day" with a shortcut to the focus tiles.
6) **Needs attention** (only shown when non-empty): overdue tasks count, categories over 90 % of budget, bills due within 3 days, sync conflicts.

## 7. Glossary (use these words exactly in code and UI)

1) **Account** — a place money sits (Cash, Cheque, Savings, Credit card).
2) **Transaction** — a posted expense, income or transfer. **Scheduled transaction** — a forecast occurrence of a recurring rule that is not yet posted.
3) **Budget** — a monthly limit for one category. **Remaining** — budget minus spent.
4) **Task** — a to-do. **Quadrant** — Eisenhower cell: Q1 Do, Q2 Schedule, Q3 Quick, Q4 Later.
5) **Event** — a calendar entry with start/end. **Time block** — a (usually recurring) reserved span such as "Work 09:00–17:00", optionally with a focus target (a project or task).
6) **Routine** — ordered checklist steps at a time of day (e.g. Morning routine).
7) **Focus session** — one run of the Pomodoro timer, made of **segments** (focus / short break / long break).
8) **Exercise**; **Ladder** (ordered easier→harder variations of one movement); **Rung** (one variation on a ladder); **Workout template**; **Program** (weekly schedule of templates); **Workout session** (a logged performance); **Set log**.
9) **Capture** — the global quick-add sheet.

## 8. Non-functional requirements

1) Cold start to interactive under 1.5 s on iPhone 12-class hardware; lists scroll smoothly with 10 000 transactions.
2) Every write is saved locally before the UI confirms it. No spinner ever blocks a local save on the network.
3) Any destructive action has a confirm dialog or a 5-second Undo toast.
4) Accessibility: Dynamic Type up to XXL without clipping, VoiceOver labels on all controls and charts, 44×44 pt minimum tap targets, never colour-only meaning.
5) Privacy: data lives on the devices and Bjorn's VM only. No analytics, no third-party SDKs that phone home.
6) Every calculated number shown in the UI must come from a `TandemCore` function that has a unit test.
