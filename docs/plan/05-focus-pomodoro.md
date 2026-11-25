# 05 — Focus (Adaptive Pomodoro Timer)

## 1. Product intent

1) FOC-1 **One tap to start.** "Start focus" on a task, time block, event, project, Home card, widget or notification starts a running timer immediately. The user never sets lengths, counts or breaks before starting.
2) FOC-2 **Adaptive.** The timer plans the whole session — how many focus segments, how long, where the breaks go — from the time available, and tunes itself to how the user actually works.
3) FOC-3 **Automatic.** Segments advance by themselves (focus → break → focus …) with a sound/haptic/notification at each boundary. No "start next pomodoro" taps.
4) FOC-4 **Works when the app is closed.** All boundaries are pre-scheduled as local notifications and shown in a Live Activity; timing is computed from timestamps, never from a ticking in-memory counter.

## 2. Vocabulary

1) **Session** — one run from Start to finish/stop. Has a **plan**: an ordered list of segments.
2) **Segment** — `focus`, `short_break` or `long_break`, with planned seconds.
3) **Budget** — total minutes available for the session (focus + breaks).
4) **Profile** — the user's learned preferred focus length and break ratio (§5).

## 3. Where the budget comes from (in priority order)

1) Started from a **time block or event that is currently in progress** → budget = minutes from now until its end. (Started before the block begins → budget = block duration, and the block's start is treated as now.)
2) Started from a **task with `start_time` + `duration_min` in progress** → minutes until its planned end; if not in progress → `duration_min`.
3) Started from a **task with `estimate_min`** → estimate minus focus minutes already logged on that task (minimum 15).
4) Started from a task/project with **no time information**, or from the bare Home/widget button → default budget = setting `focus_default_budget_min` (default **60**).
5) Cap: if another timed item (event/task/block that is not the container) starts before the budget ends, shorten the budget to end 2 minutes before it, when that leaves ≥ 15 minutes. Otherwise ignore the cap and show a banner "Overlaps: <title> at 11:00".
6) Budget is clamped to 10–480 minutes. Budgets are rounded down to whole minutes.

The running screen has a single unobtrusive "Adjust" control (−15 / +15 min, or "Until HH:mm") that **re-plans the remaining segments** with the same algorithm. This is optional; the default path needs no input.

## 4. Planning algorithm (`TandemCore/Focus/planSession(budgetMin, profile) -> [Segment]`)

Inputs: `B` = budget minutes; profile values `F` (preferred focus minutes, default 25, range 15–50), `r` (break ratio, default 0.20, i.e. 5 min per 25), `longEvery` = 4 focus segments, `longMin` = 15.

1) **Tiny budgets**: `B < 15` → one focus segment of `B`. `15 ≤ B ≤ F + 10` → one focus segment of `B`, no break (a break at the very end is pointless).
2) **Otherwise**: short break length `S` = clamp(round(F × r), 3, 12).
3) Choose number of focus segments `n` = round((B + S) / (F + S)), minimum 2.
4) Decide long breaks: positions after every `longEvery`-th focus segment, except after the last segment. `L` = number of long breaks = floor((n − 1) / longEvery). Short breaks count = (n − 1) − L.
5) Total break minutes `K` = shortCount × S + L × longMin.
6) Focus length `f` = floor((B − K) / n). If `f > 50` → increment `n` and recompute from step 4. If `f < 15` → decrement `n` (minimum 1) and recompute. (Loop is bounded: at most 10 iterations.)
7) Leftover minutes (`B − K − n × f`) are added one minute at a time to the earliest focus segments.
8) Output order: focus, break, focus, break, …, focus. **A session always ends with a focus segment**, never a break.
9) All segments are stored in seconds.

Required unit-test vectors (default profile F=25, r=0.2 → S=5):

1) B=10 → [focus 10].
2) B=30 → [focus 30].
3) B=60 → n = round(65/30) = 2; K = 5; f = 27, leftover 1 → [focus 28, break 5, focus 27].
4) B=120 → n = round(125/30) = 4; L = 0; K = 15; f = 26, leftover 1 → [27, 5, 26, 5, 26, 5, 26].
5) B=240 → n = round(245/30) = 8; L = floor(7/4) = 1; K = 6×5 + 15 = 45; f = floor(195/8) = 24, leftover 3 → focus lengths [25,25,25,24,24,24,24,24] with a long break (15) after the 4th focus and short breaks elsewhere.
6) Every plan's segments sum exactly to B minutes; first and last segments are focus.

Re-planning (Adjust, or resume after a long pause): call the same function with B = remaining budget and prepend nothing; if the user is currently mid-focus, the current segment keeps running and the plan is recomputed for the time after it.

## 5. Adaptation (`TandemCore/Focus/updateProfile(profile, sessionOutcome) -> profile`)

Stored in synced setting `focus_profile`: `{ F, r, samples }`. One profile for the user (not per project in v1).

After each session with total planned focus ≥ 40 minutes, compute per focus segment whether it was **clean** (completed, total pause time ≤ 60 s, not skipped) or **broken** (paused > 60 s in total, ended early by the user, or session stopped during it).

1) If ≥ 80 % of the session's focus segments were clean **and** the user tapped "Skip break" or started the next focus early in at least half of the breaks → `F += 5` (max 50).
2) Else if all focus segments were clean and the end-of-session rating (§6.6) was "Could have gone longer" → `F += 5` (max 50).
3) Else if ≥ 50 % of focus segments were broken, or the rating was "Too long" → `F −= 5` (min 15).
4) Otherwise unchanged.
5) Break ratio: if the user extended breaks ("+2 min") in at least half of the breaks → `r = min(0.30, r + 0.02)`; if breaks were skipped in at least half → `r = max(0.12, r − 0.02)`.
6) Changes apply to the next session, never mid-session. At most one step per session, and at most one step per calendar day.
7) Settings → Focus shows the current learned values in plain words ("Tandem currently plans ~30-minute focus stretches with 6-minute breaks") with "Reset to 25/5" and a "Lock lengths" toggle that freezes adaptation and exposes manual F (15–50) and break length.

## 6. Running experience

### 6.1 Start

1) On Start: build the plan, create the `focus_session` row (status `running`), store the plan, record `started_at`, schedule notifications for every boundary, start the Live Activity, present the full-screen timer. Target: under 300 ms, no intermediate screen.
2) If a session is already running, Start focus on another item asks: "Switch focus to <title>?" (Switch keeps the timer and plan, changes the linked task from now on) / Cancel.

### 6.2 Full-screen timer (design in `09-design.md` §7.5)

1) Large circular progress ring for the current segment with remaining time `mm:ss` in the centre (monospaced digits).
2) Above: what you are focusing on (task title / "Project A" / block title). Tap to change the linked task (picker of the project's open tasks).
3) Below the ring: segment strip — one pill per segment (wide = focus, narrow = break), completed ones filled, current one pulsing; label "Focus 2 of 4 · break at 10:55 · ends 12:00".
4) Controls: Pause/Resume (primary), "Skip" (ends the current segment now and moves to the next), "Stop" (ends the session; confirm if more than 5 minutes remain), "Adjust".
5) In a break: calm colour shift, text "Break — stand up, look away", buttons "Skip break" and "+2 min".
6) Checkbox to mark the linked task complete without leaving the timer; the subtasks of the linked task are shown as a compact checklist.
7) Screen stays awake while the timer screen is visible in a focus segment (`isIdleTimerDisabled`), setting-controlled.
8) Swipe down minimises to the **mini-bar** above the tab bar (shows segment type icon, remaining time, pause button; tap to expand).

### 6.3 Timing model (FOC-5)

1) State is `{ plan, segmentIndex, segmentStartedAt, pausedAt?, accumulatedPauseSec }` persisted in the `focus_session` row on every transition. Remaining time = planned − (now − segmentStartedAt − pauses). On app relaunch the timer is reconstructed from this row, fast-forwarding through any segments whose end time has passed.
2) Automatic advance: when a segment's end time passes, the next begins at exactly that timestamp (not at the time the app noticed).
3) Pause: cancels pending boundary notifications; Resume re-schedules them shifted by the pause length. A pause longer than 15 minutes prompts on return: "Still focusing?" → Resume and re-plan the remaining time / End session.
4) If the user pauses during a break, the break simply extends.

### 6.4 Alerts

1) At each boundary: local notification (time-sensitive interruption level if permitted) with distinct sounds for "focus starts" and "break starts"; in-app: haptic + chime. Titles: "Break time — 5 min" / "Back to focus — 26 min" / "Session complete — 104 min focused".
2) Notification actions: on break-start: "Skip break"; on focus-start: "Pause"; on complete: "Mark task done".
3) Live Activity + Dynamic Island: segment type, countdown (`Text(timerInterval:)` so it ticks without updates), linked title, segment i of n. Because there is no push, the Live Activity is updated when the app is running or woken (notification action, widget intent, background refresh). Limitation to design for: while the app is suspended iOS will not re-render the activity at a boundary on its own. Therefore (a) the content state carries the current segment end time AND the next segment ("then: Break 5 min"), (b) `staleDate` is set to the current segment end, and the stale layout shows the next segment counting from that end time using the full schedule stored in the content state, (c) the boundary notification is the authoritative alert, (d) the activity is refreshed to the true state whenever the app gets runtime. Whether a nested `TimelineView` can switch segments unaided inside a Live Activity MUST be tested on-device in M5; use it if it works. (Live Activities last up to 8 hours, matching the 480-minute cap.)

### 6.5 Finishing

1) Natural end → summary sheet: total focused minutes, segments completed, linked task with "Mark done" / "Not done yet", "Go again" (starts a new session with the default budget), and the one-tap rating in item 6.6.
2) Stop early → same sheet with actual figures; segments not started are discarded.
3) Focus minutes are logged per segment against the linked item/project (`focus_segment_log`).

### 6.6 Rating (optional, one tap, never blocks)

Three chips on the summary sheet: "Too long" · "About right" · "Could have gone longer" (refers to the focus stretch length). Skippable; feeds §5.

## 7. Tables (synced)

1) `focus_session`: `item_id NULL`, `project_id NULL`, `title_snapshot TEXT`, `budget_min INTEGER`, `plan TEXT` (JSON array of `{type, sec}`), `status TEXT` (`running|paused|completed|stopped`), `started_at INTEGER`, `ended_at INTEGER NULL`, `segment_index INTEGER`, `segment_started_at INTEGER`, `paused_at INTEGER NULL`, `accumulated_pause_sec INTEGER`, `rating TEXT NULL` (`too_long|right|longer`), `device_id TEXT`.
2) `focus_segment_log`: `session_id`, `idx INTEGER`, `type TEXT`, `planned_sec`, `actual_sec`, `started_at`, `ended_at`, `pause_sec`, `outcome TEXT` (`completed|skipped|stopped`), `item_id NULL`, `project_id NULL`.
3) A running session syncs like any row, so another device shows "Focus running on iPhone" with the live countdown (read-only there, with a "Take over here" button that sets `device_id`). Only the owning device schedules the boundary notifications.

## 8. Stats (Plan → Today → focus chip, and Home card)

1) Today: focused minutes, sessions. This week: bar per day, total, by project.
2) Per task: total focused minutes shown in task detail. Per project: this week / all time.
3) No streaks, no gamification in v1.

## 9. Settings → Focus

1) Default budget when nothing else is known (15–240, default 60).
2) Lock lengths toggle + manual lengths (§5.7); long break every N focus segments (default 4) and long break minutes (default 15).
3) Sounds (per boundary on/off, choice of 3 chimes), haptics, keep screen awake.
4) Auto-start prompt at time block start (notification with Start focus action) on/off.

## 10. Acceptance checks (FOC-A)

1) From a block 09:00–11:00 at 09:00, one tap produces the plan in §4 vector 4 and a running countdown.
2) Killing the app mid-session and reopening shows the correct segment and remaining time; boundary notifications still fired on time while it was closed.
3) Locking the phone shows the Live Activity counting down; at the boundary the break notification fires on time and the activity shows the break (directly, or via its stale layout) without opening the app.
4) Pause for 3 minutes then resume shifts all later boundaries by 3 minutes.
5) After several clean sessions with skipped breaks, the next plan uses a longer focus length; Settings shows the new value; "Reset" returns to 25/5.
6) Focus minutes appear on the linked task and project.
7) All vectors in §4 pass as unit tests.
