# 06 — Train Module (adaptive home bodyweight workouts)

## 1. Product intent

1) GYM-1 All workouts are **home, bodyweight** workouts. No gym machines, no barbell tracking. Optional household equipment only (wall, chair, sturdy table, door + towel, step, pull-up bar, anchor) and each item can be switched off in settings. Equipment defaults (Bjorn, 2026-11-25): ON — floor, wall, chair, table, door + towel; OFF until confirmed — step, anchor, pull-up bar (Bjorn has no pull-up bar). Ladders must still produce effective rungs with only the ON set (e.g. the Row/pull ladder's first five rungs).
2) GYM-2 **Today first.** Opening Train shows the workout scheduled for today, ready to start in one tap.
3) GYM-3 **Tiles for "I feel like…" days.** A grid of focus tiles (Chest, Back, Legs, Core …). Tapping one builds a workout for that focus at the user's current levels.
4) GYM-4 **Full logging.** Every set is logged (reps or seconds), with a difficulty rating per exercise.
5) GYM-5 **Adaptive.** The app tracks the user's level on each movement and automatically asks for more reps, more sets, or a harder variation when things are easy — and backs off when they are too hard. Changes are always shown and can be declined.
6) GYM-6 The weekly program is **designed by the building agents** (Bjorn's instruction, 2026-11-25): §7.3 is the designed baseline — refine it into a coherent progressive plan and document the reasoning. Programs and templates are **data**, editable in-app and importable as JSON (§8), so Bjorn can adjust them.

## 2. Domain model

1) **Ladder** — one movement pattern with ordered **rungs** from easiest to hardest (e.g. Push-up ladder: wall → incline → knee → full → diamond → decline → archer). Belongs to one primary **focus area**.
2) **Exercise (rung)** — a concrete variation. Has a **mode** and a target range:
   1) `reps` — count per set, range [lo, hi].
   2) `reps_each_side` — count per side.
   3) `hold` — seconds per set, range [lo, hi].
   4) `hold_each_side`.
   5) `interval` — work seconds (cardio moves; used in circuits).
3) **Ladder state** (per user, per ladder) — current rung, current sets, current target (reps or seconds), streak counters, last performed date. This is what the adaptive engine updates.
4) **Workout template** — a named ordered list of **slots**. A slot references a **ladder** (so the engine picks the current rung and target) and has `sets` override (optional) and `rest_sec`. A slot may instead pin a specific exercise (`pinned_exercise_id`) — then only the reps/sets adapt, not the variation.
5) **Program** — weekly schedule: for each weekday, a template or Rest, plus a preferred start time. One active program.
6) **Workout session** — one performed workout: source (`program|tile|template|custom`), start/end, per-exercise results, overall rating.
7) **Set log** — one row per performed set.

## 3. Focus areas and tiles

1) Areas (enum `area`): `chest`, `back`, `shoulders`, `arms`, `legs`, `glutes`, `core`, `cardio`, `mobility`. Tiles shown: **Chest, Back, Shoulders, Arms, Legs, Glutes, Core, Full body, Cardio, Stretch**.
2) Each tile shows: icon/illustration, name, "last trained 3 days ago", and a small freshness indicator (ready / trained recently). Never colour-only.
3) Tapping a tile opens a **preview sheet**: generated exercise list with targets, estimated duration, a duration selector (Quick 10 · Standard 20 · Long 35 minutes; last choice remembered), "Shuffle", and **Start**.
4) Generator (`TandemCore/Gym/generateWorkout(area, minutes, states, equipment, history)`):
   1) Candidate ladders = ladders whose primary area is the tile's area, plus ladders listing it as secondary (ranked after primaries), filtered to those with at least one rung whose equipment is available.
   2) Number of slots: Quick 3, Standard 4–5, Long 6–7 (never more slots than candidates × 2; a ladder may appear twice only in Long, using the rung below the current one for the second appearance as a back-off set block).
   3) Order candidates by least recently performed first; tie → ladder `sort_order`.
   4) Full body = 1 push (chest or shoulders), 1 pull (back), 1 legs, 1 glutes/hinge, 1 core; Long adds 1 cardio finisher and a second core.
   5) Cardio = interval circuit: N cardio moves × rounds, work/rest from the cardio ladder state (default 30 s work / 30 s rest), total fitted to the chosen minutes.
   6) Stretch = fixed mobility routine (not adaptive): list of holds 30–45 s each fitted to the minutes.
   7) Each slot uses the ladder state's current rung, sets and target; rest = 60 s (reps ≤ 8 or hold modes: 90 s).
   8) Estimated duration = Σ sets × (work time + rest), work time = reps × 3 s (× 2 for each-side) or hold seconds; shown rounded to 5 minutes.
5) A tile workout done on a day that also has a program workout does not replace it; both can be logged. If the user starts a tile workout instead, the program workout's card offers "Skip today's Push A?" afterwards.

## 4. Screens

### 4.1 Train → Today

1) Header: date, weekly dots (Mon–Sun: scheduled / done / rest / missed).
2) **Today card**: template name, exercise count, estimated minutes, scheduled time, primary button **Start workout**; secondary: "Swap day" (pick another template), "Skip today". On a rest day: "Rest day" + "Do something anyway" scrolls to tiles.
3) **Focus tiles** grid (2 columns phone, 5 iPad).
4) **Recent**: last 3 sessions (name, duration, date) → History.

### 4.2 Workout player (full-screen; phone-first, one exercise at a time)

1) Top: progress "Exercise 2 of 5", elapsed time, close (asks: Save and finish / Discard / Keep going).
2) Exercise card: name, level chip "Level 4 of 8" (rung position on its ladder), target line "3 sets × 8 reps" (or "3 × 30 s", "8 each side"), 2–3 short form cues, equipment note. Illustration slot (v1: styled glyph/silhouette placeholder per ladder; real illustrations LATER).
3) **Set row tracker**: one pill per set. Current set shows a large stepper pre-filled with the target (− / value / +) and a big **Done** button: one tap logs the target; adjust the number first if the actual differs. Hold modes: big **Start** → 3-2-1 → countdown ring → auto-logs achieved seconds (Stop early logs the elapsed seconds).
4) After Done: **rest timer** auto-starts (ring countdown, "+15 s", "Skip"); at zero: haptic + chime and the next set becomes active. Rest timer continues correctly in background (timestamp-based) with a local notification at zero.
5) Mid-exercise swap buttons: **Easier** / **Harder** — immediately switches to the adjacent rung for the remaining sets of this session and records a `manual_swap` (strong signal for the engine, §5.5).
6) After the last set of an exercise: **difficulty chips** (one tap, required to continue but with a default-highlighted suggestion): **Easy** · **Good** · **Hard** · **Couldn't finish**. Suggestion = Couldn't finish if any set was below 60 % of target, Hard if any set below target, otherwise Good.
7) "Next" preview at the bottom (next exercise name).
8) Finish screen: duration, sets done, per-exercise result with rating, **"Next time" list** — every change the engine decided (§5), each with a plain-language reason and a "Not yet" toggle to decline; overall session rating (Too easy / Right / Too hard; optional); notes field; **Save**.
9) The session is saved continuously (every set), so a crash or app kill resumes on relaunch ("Resume Push A?").
10) Screen stays awake during the player.

### 4.3 Train → Library

1) Ladders grouped by area. Each ladder shows its rungs as a vertical ladder with the current rung highlighted, current target ("3 × 8"), and history sparkline.
2) Ladder detail: per-rung description and cues, chart of best set per session over time (reps or seconds, with rung changes marked), "Set my level" (manual rung/target override), "Reset".
3) Custom exercises/ladders: create ladder (name, area, rungs with mode/range/equipment/cues). Seed ladders can be edited; edits are local data like any other.

### 4.4 Train → Program

1) Week grid Mon–Sun: template or Rest per day, start time. Tap to change; drag to swap days.
2) Templates list: create/edit (name, slots: ladder or pinned exercise, sets override, rest). Duplicate, archive.
3) Import/export JSON (§8).

### 4.5 Train → History

1) Calendar month with done-days marked; list of sessions; session detail with every set.
2) Stats cards: sessions this week/month, total minutes, per-area "last trained", level-ups in the last 30 days (list). No streak pressure; a simple "weeks with ≥ planned sessions" count is acceptable.

## 5. Adaptive engine (`TandemCore/Gym/progress(state, rung, result) -> (newState, decision)`)

Runs once per ladder at session save, using that session's sets for the ladder. Pure function; every rule below has unit tests.

### 5.1 State per ladder

`rung` (index), `sets` (2–5, default 3), `target` (reps or seconds, within the rung's [lo, hi]), `easy_streak`, `struggle_streak`, `top_streak`, `last_performed` (local date), `locked` (0/1 — user froze this ladder).

### 5.2 Inputs from the session

1) `hit` = every planned set reached the target. `ratio` = total achieved / total planned.
2) `rating` ∈ easy | good | hard | failed.
3) `manual_swap` ∈ none | easier | harder.
4) Step size `step`: reps modes 1 (2 when the range span hi − lo ≥ 10); hold modes 5 s.

### 5.3 Rules (first matching rule wins)

1) **Locked** → no change.
2) **Returning after a break**: if `last_performed` is more than 21 days before this session → no progression this session regardless of rating; and at session *start* the target shown is reduced by 2 steps (not below lo). More than 60 days → also drop one rung (target = middle of that rung's range).
3) **Manual swap harder** kept through the end of the exercise with rating easy/good → adopt the harder rung: `rung += 1`, `target = lo`, streaks reset. Decision: `level_up`.
4) **Manual swap easier** → adopt the easier rung: `rung −= 1`, `target` = hi − 2 steps of that rung, streaks reset. Decision: `level_down`.
5) **Easy** and hit → `easy_streak += 1`, `target += 2 × step` (cap hi). Then: if `easy_streak ≥ 2` and target ≥ midpoint of range → **level up** (rule 5.4).
6) **Good** and hit → `target += step` (cap hi); `easy_streak = 0`, `struggle_streak = 0`. If the session was performed at `target == hi` → `top_streak += 1`; if `top_streak ≥ 2` → **level up**.
7) **Good** and not hit → no change ("repeat until all sets reach the target").
8) **Hard** and hit → no change; streaks reset to 0. **Hard** and not hit → `struggle_streak += 1`; if `ratio < 0.8` → `target −= step` (floor lo).
9) **Failed** → `struggle_streak += 1`, `target −= 2 × step` (floor lo).
10) After 8/9: if `struggle_streak ≥ 2` and target == lo → **level down** (rule 5.4).

### 5.4 Level changes

1) **Level up**: if a higher rung exists whose equipment is available → `rung += 1`, `target = lo` of the new rung, `sets` unchanged, streaks reset. If already on the top available rung → **add a set** (`sets += 1`, max 5, `target` = max(lo, target − 2 × step)); if sets is already 5 → raise that rung's personal `hi` by 2 steps (stored in state as `hi_bonus`) and continue.
2) **Level down**: if a lower rung exists → `rung −= 1`, `target` = hi − 2 steps of the lower rung. If on the lowest rung → `sets −= 1` (min 2); if sets is already 2 → no change and decision `hold_at_floor`.
3) At most one level change per ladder per session. A declined change ("Not yet") leaves state as if rule 7 applied and suppresses the same suggestion for the next 2 sessions.

### 5.5 Decision output (drives the "Next time" list)

`{ kind: more_reps | fewer_reps | add_set | remove_set | level_up | level_down | hold | deload, from, to, reason }`. Reason templates, e.g.: "Easy two sessions in a row → moving from Knee push-ups to Push-ups, starting at 3 × 5." / "All sets hit and it felt good → 3 × 9 next time." / "Missed the target twice at the lowest reps → back to Incline push-ups for now."

### 5.6 Session-level adaptation

1) If the overall session rating is "Too hard" in 2 consecutive sessions of the same template → suggest removing the last slot or one set from every slot (user chooses). "Too easy" twice → suggest adding a set to every slot (max 5) or a finisher.
2) Never auto-change the program schedule.

### 5.7 First use (calibration)

1) Onboarding in Train (skippable): four quick self-report questions with chips — max push-ups in one go (0 / 1–5 / 6–15 / 16–30 / 30+), squats (same style), plank hold (under 20 s / 20–45 / 45–90 / 90+), and "pull equipment available?" Maps to starting rungs via a table in `gym-seed.json`.
2) Without calibration every ladder starts at its `default_rung` with target = lo.
3) The Easier/Harder swap during the first sessions corrects any mis-calibration quickly (rules 3–4).

### 5.8 Required unit-test scenarios

1) Knee push-up (6–15), target 8, 3 sets hit, Good → target 9.
2) Same, Easy twice in a row from target 9 → 11, then 13 and level up to Push-up at lo with streaks reset.
3) Target at hi, Good + hit twice → level up.
4) Top rung, level-up condition → sets 3 → 4 and target reduced by 2 steps.
5) Failed twice at lo → level down to previous rung at hi − 2 steps.
6) Lowest rung, failed twice at lo, sets 3 → 2; again → `hold_at_floor`.
7) 30-day gap → no progression that session, displayed target reduced by 2 steps.
8) Equipment unavailable for the next rung → skips to add-set behaviour.
9) Declined level-up is not re-suggested for 2 sessions.
10) Hold mode steps by 5 s.

## 6. Planner integration and notifications

1) Each program day produces a virtual timeline block at its start time (duration = estimated minutes) in Plan → Today, with "Start workout". Completed sessions show as done blocks at their actual time.
2) Reminder notification at the scheduled time ("Push A · ~25 min · Start"), toggle in Settings → Notifications. One evening nudge (default 18:00) if a scheduled workout is not done and not skipped; off by default.
3) Home card and the Train widget show today's workout (see `00-overview.md` §6, `08-widgets-notifications.md`).
4) Natural language: "log 20 push-ups", "chest workout now", "move today's workout to 18:00" (see `07-natural-language.md`).

## 7. Seed content (`core/Fixtures/gym-seed.json`; deterministic UUIDv5 ids)

### 7.1 Ladders (rung order easiest → hardest; `[lo–hi]`; default rung marked *)

1) **Push-up** (chest; secondary arms, shoulders): Wall push-up [8–15] (wall) · Incline push-up [8–15] (chair/table) · Knee push-up* [6–15] · Push-up [5–15] · Diamond push-up [5–12] · Decline push-up [5–12] (chair) · Archer push-up [3–8 each side] · One-arm incline push-up [3–8 each side] (table).
2) **Dip** (arms; secondary chest): Bench dip, knees bent* [6–15] (chair) · Bench dip, legs straight [6–15] (chair) · Feet-elevated bench dip [6–12] (2 chairs).
3) **Pike press** (shoulders): Pike hold [hold 15–40 s] · Pike push-up* [4–12] · Feet-elevated pike push-up [4–10] (chair) · Wall handstand hold [hold 15–60 s] (wall) · Handstand push-up negative [2–6] (wall) · Wall handstand push-up [1–8] (wall).
4) **Row / pull** (back; secondary arms): Prone Y-raise* [8–15] · Prone pull-down (superman pull) [8–15] · Door towel row [6–15] (door + towel) · Table row, knees bent [5–12] (table) · Table row, legs straight [5–12] (table) · Pull-up negative [3–6] (bar) · Pull-up [1–10] (bar).
5) **Squat** (legs; secondary glutes): Chair sit-to-stand [8–15] (chair) · Squat* [10–20] · Tempo squat, 3 s down [8–15] · Split squat [6–12 each side] · Reverse lunge [6–12 each side] · Bulgarian split squat [6–12 each side] (chair) · Assisted pistol squat [3–8 each side] (door/chair) · Pistol squat [2–8 each side].
6) **Hinge / bridge** (glutes; secondary legs): Glute bridge* [10–20] · Single-leg glute bridge [6–15 each side] · Hip thrust [8–15] (chair) · Single-leg hip thrust [6–12 each side] (chair) · Nordic curl negative [2–6] (anchor).
7) **Calf raise** (legs): Calf raise* [12–25] · Single-leg calf raise [8–20 each side] · Single-leg calf raise on step [8–15 each side] (step).
8) **Plank** (core): Knee plank [hold 20–45 s] · Plank* [hold 20–60 s] · Long-lever plank [hold 15–45 s] · Plank shoulder taps [10–24] · Plank walk-out [5–12].
9) **Hollow** (core): Dead bug* [6–12 each side] · Tuck hollow hold [hold 15–40 s] · Hollow hold [hold 15–45 s] · Hollow rocks [8–20].
10) **Leg raise** (core): Lying knee raise* [8–15] · Lying leg raise [6–15] · Reverse crunch [8–15] · V-up [5–12].
11) **Side plank** (core): Knee side plank [hold 15–40 s each side] · Side plank* [hold 15–45 s each side] · Side plank with leg lift [hold 10–30 s each side].
12) **Back extension** (back; secondary glutes): Superman hold* [hold 15–40 s] · Superman raises [8–15] · Reverse snow angel [6–12].
13) **Cardio** (cardio; interval mode, work seconds [20–45], step 5 s): Marching in place · Step jacks · Jumping jacks* · High knees · Mountain climbers · Burpee without push-up · Burpee.
14) **Mobility** (mobility; fixed, not adaptive): Cat-cow, World's greatest stretch, Hip flexor stretch, Hamstring stretch, Child's pose, Chest doorway stretch, Thoracic rotation, Deep squat hold.

Each rung in the seed file also has 2–3 one-line form cues written by the implementing agent, reviewed by Bjorn.

### 7.2 Calibration map — in the seed file; e.g. push-ups 0 → Incline, 1–5 → Knee, 6–15 → Push-up at lo, 16–30 → Push-up at hi − 2, 30+ → Diamond.

### 7.3 Placeholder program (replace with Bjorn's — OPEN Q5)

1) Mon **Push A**: Push-up, Pike press, Dip, Plank.
2) Tue Rest.
3) Wed **Legs & Core**: Squat, Hinge/bridge, Calf raise, Leg raise, Side plank.
4) Thu Rest.
5) Fri **Pull & Full**: Row/pull, Back extension, Push-up, Squat, Hollow.
6) Sat optional **Cardio 15**.
7) Sun Rest.
Default start time 06:30; all slots 3 sets, rest 60–90 s.

## 8. Program/template JSON import format

```json
{ "program": { "name": "My plan",
    "days": { "mon": {"template": "Push A", "time": "06:30"}, "tue": null, "wed": {"template": "Legs & Core"} } },
  "templates": [ { "name": "Push A",
      "slots": [ { "ladder": "Push-up", "sets": 3, "rest_sec": 75 },
                 { "exercise": "Diamond push-up", "sets": 2, "rest_sec": 60 } ] } ] }
```

Names match ladders/exercises case-insensitively; unknown names are listed in an import report and created as single-rung custom ladders (mode reps, range 5–15) for the user to refine.

## 9. Tables (all carry sync columns)

1) `ladder`: `name`, `area`, `secondary_areas TEXT` (JSON), `default_rung INTEGER`, `adaptive INTEGER`, `is_seed INTEGER`, `archived`, `sort_order`.
2) `exercise`: `ladder_id`, `rung INTEGER`, `name`, `mode TEXT`, `lo INTEGER`, `hi INTEGER`, `equipment TEXT` (JSON array of `wall|chair|table|door_towel|step|bar|anchor`), `cues TEXT` (JSON array), `glyph TEXT`.
3) `ladder_state`: id = ladder_id; `rung`, `sets`, `target`, `hi_bonus`, `easy_streak`, `struggle_streak`, `top_streak`, `last_performed TEXT NULL`, `locked`, `suppress_until_sessions INTEGER`.
4) `workout_template`: `name`, `archived`, `sort_order`. `template_slot`: `template_id`, `ladder_id NULL`, `pinned_exercise_id NULL`, `sets NULL`, `rest_sec`, `sort_order`.
5) `program`: `name`, `active INTEGER`. `program_day`: `program_id`, `weekday INTEGER` (1 = Mon … 7 = Sun), `template_id NULL`, `start_time TEXT NULL`.
6) `workout_session`: `date TEXT`, `source TEXT`, `template_id NULL`, `area NULL`, `title`, `started_at`, `ended_at NULL`, `status TEXT` (`in_progress|completed|discarded`), `rating TEXT NULL`, `notes`, `plan TEXT` (JSON snapshot of the slots/targets as started).
7) `session_exercise`: `session_id`, `ladder_id`, `exercise_id`, `idx`, `target`, `sets_planned`, `rating TEXT NULL`, `manual_swap TEXT`, `decision TEXT NULL` (JSON from §5.5), `decision_declined INTEGER`.
8) `set_log`: `session_exercise_id`, `set_idx`, `target`, `actual`, `done_at`.
9) `program_day_log`: id = UUIDv5(program_id, date); `date`, `status TEXT` (`done|skipped|moved`), `moved_time TEXT NULL`, `session_id NULL`.
10) Equipment availability: synced setting `gym_equipment` (JSON array).

## 10. Acceptance checks (GYM-A)

1) Train opens on today's workout; Start → first exercise in one tap.
2) Logging a set at target is one tap; rest timer starts by itself and alerts at zero, also with the phone locked.
3) Chest tile → preview → Start produces a chest-focused workout at current levels within 2 taps.
4) Rating an exercise Easy in two consecutive sessions produces a level-up proposal on the finish screen with a reason; accepting it changes the next session's exercise; "Not yet" keeps it.
5) Rating Couldn't finish twice at minimum reps regresses the variation.
6) Killing the app mid-workout offers to resume with all logged sets intact.
7) The workout appears on the Plan timeline and is marked done after saving.
8) Importing the JSON in §8 creates the program and templates.
9) All §5.8 scenarios pass as unit tests.
