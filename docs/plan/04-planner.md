# 04 — Plan Module (to-dos, Eisenhower matrix, calendar, time blocks, routines)

Reference feel: Structured (visual day timeline), Todoist (fast capture), Fantastical (calendar). Read `00-overview.md` and `01-architecture.md` §6–7 first. The Pomodoro timer is in `05-focus-pomodoro.md`.

## 1. Item types on the planner

1) **Task** — something to do. May have a due date, a scheduled start time and duration, a project, subtasks, recurrence. Has Eisenhower flags.
2) **Event** — a Tandem-native calendar entry with start and end (or all-day). No completion state.
3) **Time block** — a reserved span, usually recurring ("Work 09:00–17:00 weekdays", "Deep work Tue/Thu 14:00–16:00"). A block can carry a **focus target**: a project or a specific task ("this time is for Project A"). Blocks are the main launch point for the Pomodoro timer.
4) **Routine** — a named, ordered checklist at a time of day ("Morning routine 06:00": water, stretch, shower). Recurring.
5) **External event** — read-only mirror of a device calendar event (EventKit).
6) **Virtual items from other modules** — today's workout (`06-gym.md`), bills due (`03-finance.md`). Rendered on the timeline, owned by their module.

Implementation note: tasks, events and time blocks share one table `item` with a `kind` column (`task|event|block`) because they share almost all fields (title, date, time, duration, recurrence, reminder, project). Routines have their own tables.

## 2. Task fields (PLN-1)

1) `title` (required).
2) `notes` (plain text, multi-line).
3) `due_date` (local date, optional) — the deadline.
4) `scheduled_date` + `start_time` + `duration_min` (optional) — when the user plans to do it. A task with a start time appears on the timeline.
5) `important` (0/1) and `urgent_override` (`null|0|1`) — see §3.
6) `project_id` (optional), `tags`.
7) `estimate_min` (optional; total effort estimate, used by Focus; falls back to `duration_min`).
8) Subtasks: child rows in `subtask` (title, done, sort_order).
9) `rrule` + `series_start` for recurring tasks (see `01-architecture.md` §7).
10) `reminder_offset_min` (null = none; 0 = at start/09:00 on due date; N = minutes before).
11) `status`: `open|done|skipped`; `completed_at`.
12) A task with no `due_date` and no `scheduled_date` is in the **Inbox**.

## 3. Eisenhower matrix (PLN-2) — the heart of to-dos

### 3.1 Quadrants

1) **Q1 Do** — important and urgent. Colour: red-coral. "Do it today."
2) **Q2 Schedule** — important, not urgent. Colour: blue. "Give it a time."
3) **Q3 Quick** — urgent, not important. Colour: amber. "Do it fast, batch it, or delegate." (Classic name is "Delegate"; Tandem is single-user so the label is **Quick**. A task in Q3 can carry an optional free-text `delegated_to` shown as "→ Name".)
4) **Q4 Later** — neither. Colour: grey. "Drop it or do it if there is spare time."

### 3.2 How a task gets its quadrant (deterministic, in `TandemCore/Planner/quadrant()`)

1) `important` is set **only by the user** (star toggle in the task form, default off; NL capture sets it for `!`, `!!`, "important"; projects can have `default_important = 1`).
2) `urgent` is **derived** unless overridden:
   1) If `urgent_override` is 0 or 1 → that value.
   2) Else urgent = the task has a `due_date` or `scheduled_date` and the earliest of them is ≤ today + `urgent_window_days` (setting, default **2**; so due today, tomorrow, or the day after, or overdue).
   3) Tasks with no date are not urgent.
3) Quadrant = (important, urgent) → Q1 (1,1), Q2 (1,0), Q3 (0,1), Q4 (0,0).
4) Consequence: a Q2 task automatically moves into Q1 as its date approaches. This is intended; the matrix view shows a small "↑ moved today" marker on tasks whose quadrant changed since yesterday.

### 3.3 Matrix view (Plan → Matrix)

1) 2×2 grid filling the screen. Column headers: "Urgent", "Not urgent". Row headers (rotated or leading labels): "Important", "Not important". Each cell has its quadrant name, verb hint, task count and a tinted background at 8–12 % opacity of the quadrant colour.
2) Each cell lists its open tasks (title, due chip, project dot), scrollable independently; shows up to ~5 on phone with "+N more". Tapping the cell header opens the quadrant full-screen as a normal list.
3) **Drag a task between cells** to re-classify:
   1) Moving across rows sets `important`.
   2) Moving across columns sets `urgent_override` to the target column's value. If the derived value already equals the target, clear the override (set null) instead.
   3) Haptic on drop; Undo toast.
4) Accessible alternative to drag: long-press → "Move to…" menu listing the four quadrants.
5) Scope filter at the top: Today | This week | All open (default **All open**), and project filter.
6) "+" in each cell creates a task pre-set to that quadrant (important flag and urgent_override set accordingly).
7) iPad: same grid with more rows visible; phone portrait: the grid stays 2×2 (compact cards), never collapses into a single list.

### 3.4 Ordering rule used everywhere tasks are listed (Today list, Home card, widgets)

Sort by: quadrant (Q1, Q2, Q3, Q4) → has start time today (earlier first) → due date (earlier first, none last) → `sort_order`. Function `TandemCore/Planner/taskOrder()`.

## 4. Plan sub-views

### 4.1 Today (default landing of Plan)

1) **Week strip** at top: 7 days of the selected week (Mon–Sun by default), today highlighted, dots under days that have items; swipe for previous/next week; tap month label → month picker; "Today" button when away from today.
2) **Timeline** (vertical, scrollable, 05:00–24:00 by default, auto-scrolls to now): hour grid; a red current-time line; items as rounded blocks sized by duration (minimum visual height = 30 min):
   1) Events: solid tinted block in the calendar's colour.
   2) External events: same with a hatched/outlined style and a small calendar-source glyph; not editable.
   3) Time blocks: full-width soft background band with the block title and focus target; tasks scheduled inside sit on top of it.
   4) Tasks: block with a leading checkbox circle; quadrant colour on the left edge.
   5) Routines: compact block with a progress count ("2/5"); tap to expand the steps as checkboxes.
   6) Workout: Train-coloured block with "Start workout".
   7) All-day strip above the grid: all-day events, bills due ("Rent R9,500 · Mark paid"), tasks due today with no time.
3) **Interactions**: tap empty slot → new item sheet prefilled with that time (type chips Task / Event / Block); drag a block's body to move (15-min snapping); drag the bottom handle to resize; drag starts only after a long-press (300 ms) to avoid accidental moves; every drag change shows an Undo toast. Tap a block → detail sheet with primary actions: Complete, **Start focus**, Edit.
4) **Agenda panel** (bottom sheet with detents): collapsed (peek ~96 pt: "3 tasks left today" + add button), half, full. Content: Today's tasks in §3.4 order (overdue section first), then Inbox (unscheduled) section. Drag a task from the panel onto the timeline to schedule it (sets `scheduled_date`, `start_time`, default `duration_min` = estimate or 30). A chevron button toggles detents for accessibility.
5) iPad: timeline and agenda panel side by side (panel becomes a right column 360 pt wide); optional 3-day/7-day timeline columns.

### 4.2 Matrix — §3.3.

### 4.3 Inbox

1) Tasks with no dates. Quick-add field pinned at the bottom (natural language, see `07-natural-language.md`).
2) Swipe right: complete. Swipe left: schedule (date picker with chips Today / Tomorrow / Weekend / Next week) or delete.
3) Smart lists at top as chips: Inbox, Today, Upcoming (next 14 days grouped by day), Overdue, Completed (last 30 days), All.

### 4.4 Calendar

1) Views: Day, Week (7 columns timeline; phone landscape or iPad), Month (grid with up to 3 item chips per day + "+N"), Agenda (flat list by day). Segmented control to switch; last choice remembered.
2) Month day tap → that day's agenda below the grid (phone) or opens Day view (iPad).
3) Calendar visibility sheet: toggle Tandem events, tasks, time blocks, workouts, bills, and each device calendar.

### 4.5 Projects

1) List of projects: colour dot, name, open-task count, focus time this week.
2) Project detail: tasks (open/done), total focus time, "Start focus on this project" (picks the first open task by §3.4 order or runs unassigned to a task).
3) Fields: name, colour, icon, `default_important`, archived, sort_order.
4) Seed projects: Work, Personal, Home.

### 4.6 Routines

1) List of routines with time and days. Detail: ordered steps (title, optional `duration_min`), recurrence, start time, reminder toggle.
2) On the timeline, a routine occupies sum of step durations (minimum 15 min).
3) Per-day actions: check steps, "Skip today", "Move today" (changes time for this occurrence only — stored in `routine_log`).
4) No streak counters in v1 (avoid guilt mechanics). History shows a simple 4-week completion grid.

## 5. Recurring items and the "work on Project A" flow (PLN-3)

1) Any item kind can recur via the shared recurrence engine. UI presets: Daily, Weekdays, Weekly on selected days, Every 2 weeks, Monthly (day N / last day / nth weekday), Yearly, Custom interval.
2) **Time block focus target**: a block has `focus_project_id` and/or `focus_task_id`. The series holds the default; a single occurrence can override it ("Today this block is for Project A") — materialise the occurrence row and set its target. The block's detail sheet has a "This block is for…" picker listing projects and open tasks, with the most recently used at top.
3) From a block (or any timed task/event), **Start focus** launches the Pomodoro timer immediately with no configuration, planned for the time remaining until the block's end (details in `05-focus-pomodoro.md` §3).
4) During a block, Home → Now/Next and the lock-screen/Home widgets show the block with its target and a Start focus button.
5) Completing a recurring task occurrence marks only that occurrence. "Skip" likewise. "Delete" asks: This one / This and following / All.

## 6. Events and device calendars

1) **Tandem events** fields: title, all_day, start (local date + time + `tz`), end, location (text), notes, url, reminder_offset_min, recurrence, colour (optional, default Plan colour).
2) **Device calendars (read-only mirror)** — PLN-4:
   1) Request EventKit full-access permission only when the user turns on Settings → Calendars → "Show my device calendars". Explain why first.
   2) Read events for the range [today − 30 days, today + 180 days] from user-selected calendars; refresh on `EKEventStoreChanged` and on foreground.
   3) They are never copied into `item`. For display they are loaded live. To make them visible on other platforms, the iOS app writes a synced snapshot table `external_event` (id = hash of calendar item identifier + occurrence start; title, start, end, all_day, calendar_title, color, source_device_id). Each device replaces only the rows it sourced. Other devices show rows not sourced by themselves; if two devices source the same calendar, de-duplicate by (title, start, end).
   4) UI must label them clearly as read-only ("From iPhone Calendar"); tapping shows details and "Open in Calendar".
3) Writing to Google/Outlook/iCloud calendars is out of scope for v1.
4) Time zones: Tandem events display in the device's current zone, converted from their stored `tz`. Tasks, blocks and routines are floating local times. Unit-test an event crossing a DST boundary using `Europe/London` (South Africa has no DST).

## 7. Reminders and notifications for Plan

1) Task with start time: notify at start − offset. Task with only a due date: notify 09:00 on the due date (or offset days before, at 09:00).
2) Event: at start − offset (default 10 min; all-day events 09:00 same day).
3) Time block start: optional notification "Work block started · Start focus?" with a notification action button **Start focus** (see `08-widgets-notifications.md` §4).
4) Routine: at start time if its reminder toggle is on.
5) Daily briefing (opt-in, default 07:00): "Today: 3 events, 5 tasks (2 in Do), workout: Push A, R350/day left".
6) Because there is no push, each device schedules its own local notifications from its local data, always the next 7 days (iOS limit: 64 pending — prioritise soonest). Notification preferences are **per device** (device-local settings, never synced): a master switch plus a toggle per category (Tasks, Events, Time blocks, Routines, Focus boundaries, Bills, Budget alerts, Workouts, Daily briefing). First-run presets by device family: iPhone = all on; iPad = Focus boundaries + Bills only. Bjorn sets a different mix on each device himself (decision D23).

## 8. Completing, deleting, undo

1) Checkbox tap → animate strike-through, haptic, move to Completed after 1.5 s; Undo toast.
2) Completing a parent with open subtasks asks nothing; subtasks stay as they are (shown greyed).
3) Delete is a soft delete with Undo toast (5 s).
4) "Convert to event" on a task with a time; "Convert to task" on an event.

## 9. Tables (all carry sync columns)

1) `item`: `kind TEXT` (`task|event|block`), `title`, `notes`, `project_id NULL`, `tags TEXT` (JSON), `important INTEGER`, `urgent_override INTEGER NULL`, `delegated_to TEXT NULL`, `due_date TEXT NULL`, `scheduled_date TEXT NULL`, `start_time TEXT NULL`, `duration_min INTEGER NULL`, `estimate_min INTEGER NULL`, `all_day INTEGER`, `end_date TEXT NULL` (multi-day events), `tz TEXT NULL`, `location TEXT NULL`, `url TEXT NULL`, `color TEXT NULL`, `reminder_offset_min INTEGER NULL`, `rrule TEXT NULL`, `series_start TEXT NULL`, `series_id TEXT NULL`, `occurrence_date TEXT NULL`, `focus_project_id TEXT NULL`, `focus_task_id TEXT NULL`, `status TEXT` (`open|done|skipped`), `completed_at INTEGER NULL`, `sort_order REAL`, `source TEXT` (`manual|nl|widget|inbox`). Indexes: `(kind, scheduled_date)`, `(due_date)`, `(series_id, occurrence_date)`, `(project_id)`. Materialised occurrence ids are UUIDv5(series_id, occurrence_date) so devices converge.
2) `subtask`: `item_id`, `title`, `done INTEGER`, `sort_order`.
3) `project`: §4.5.3.
4) `routine`: `title`, `start_time`, `rrule`, `series_start`, `reminder INTEGER`, `color`, `archived`.
5) `routine_step`: `routine_id`, `title`, `duration_min NULL`, `sort_order`.
6) `routine_log`: `routine_id`, `date TEXT`, `done_step_ids TEXT` (JSON), `skipped INTEGER`, `moved_start_time TEXT NULL`. Id = UUIDv5(routine_id, date).
7) `external_event`: §6.2.3.
8) `tag`: shared with Money.

## 10. Acceptance checks (PLN-A)

1) Typing "call Sam" in the Inbox field creates an Inbox task in one step.
2) A task marked important with a due date 10 days away is in Q2; with the device date advanced to 2 days before due it is in Q1 with no user action.
3) Dragging a task from Q1 to Q4 in the matrix sets important = 0 and makes it non-urgent; Undo restores both.
4) Dragging an Inbox task onto 14:00 on the timeline schedules it today at 14:00 for its estimate (or 30 min).
5) A weekday "Work 09:00–17:00" block shows Mon–Fri only; setting today's occurrence to "Project A" does not change tomorrow's.
6) From that block at 10:10, one tap on Start focus starts a running timer with no further input.
7) Recurring task completed today shows tomorrow's occurrence as open.
8) Device calendar events appear, are visibly read-only, and are not duplicated after repeated refreshes.
9) Lists everywhere follow the §3.4 order.
