# 07 — Natural-Language Capture (rule-based, no AI)

## 1. Intent

1) NLP-1 One text field (the **Capture sheet**, plus the Inbox quick-add field and widget deep links) accepts a short sentence and turns it into a transaction, task, event, time block, or workout action.
2) NLP-2 **Deterministic**: a hand-written tokenizer + rule parser in `TandemCore/NL`. No network, no LLM, no ML model. Same input + same context → same output on every platform. (An AI layer is LATER and would only sit on top as an alternative parser producing the same `ParseResult`.)
3) NLP-3 **Live preview**: as the user types, recognised parts are highlighted in the text and shown as editable chips below (Type, Amount, Category, Date, Time, Duration, Repeat, Project, Account). Tapping a chip opens its normal picker. Tapping a highlighted span un-recognises it (treat as plain title text).
4) NLP-4 **Never invent**: fields that are not stated stay empty or take the documented default. Nothing is saved without the user pressing Save (Return key = Save when the result is valid).
5) NLP-5 Manual forms are always one tap away ("Open full form" carries over everything parsed so far).
6) English only in v1; numbers and dates in South African conventions (day before month; `R` currency).

## 2. Capture sheet behaviour

1) Opened by the centre (+) tab button, Home quick actions, widgets and deep links. Keyboard is up immediately.
1a) A mic glyph inside the field starts on-device speech recognition (SFSpeechRecognizer, `requiresOnDeviceRecognition = true` where supported) that streams text into the same field and parser — dictation needs no extra entitlements beyond the speech-recognition usage description.
2) Above the keyboard: type chips **Auto** · Expense · Income · Task · Event · Block · Workout. Selecting a chip forces the intent; Auto uses §4. The default chip is **context-aware**: the sheet knows which module/screen it was opened from and pre-selects the most likely type — Money → Expense (Income one tap away), Plan → Task, Plan → Calendar → Event, Train → Workout log, Home/everywhere else → Auto. A caption under the chips shows "Opened from {module} — defaulted to {type}". The chips remain fully switchable.
3) Under the text field: the preview card for the detected type with chips for each parsed field and a one-line summary in plain words, e.g. "Expense · R85.00 · Groceries · Cheque account · today".
4) Save: validates like the normal form of that type, saves, shows the Undo toast, clears the field and **stays open** for the next entry (a "Done" button closes). Setting: "Close capture after saving" (default off).
5) If the parser's `confidence` is `low` (§6) the Save button reads "Review" and opens the full form instead.
6) Entry points may preset the type (which beats the context default): "− Expense" button and money widget → Expense; "+ Income" → Income; to-do widget "+" → Task; "log set/workout" → Workout.

## 3. Parser architecture

1) `parse(text: String, context: ParseContext) -> ParseResult`.
2) `ParseContext`: `now`, calendar/time zone, week start, currency symbol, default account, lists of names for matching: categories (with kind), accounts, projects, ladders/exercises, workout templates, payee memory; `forcedIntent?`.
3) `ParseResult`: `intent` (`expense|income|transfer|task|event|block|workout_log|workout_start|command`), `fields` (typed, each with the source character range for highlighting), `title` (remaining text after removing recognised spans, whitespace-collapsed, leading filler words removed), `confidence` (`high|medium|low`), `warnings` (e.g. "Date is in the past").
4) Pipeline: normalise (trim, collapse spaces, keep original for ranges) → tokenise → run extractors in the fixed order of §5 (each claims spans; later extractors skip claimed spans) → decide intent (§4) → build title → validate → confidence.
5) Matching of names (categories, accounts, projects) is case-insensitive, whole-word, longest match first; then prefix match of ≥ 3 characters if unique.

## 4. Intent rules (Auto mode; first match wins)

1) Starts with or contains a **workout verb pattern**: `log <n> <exercise>` / `did <n> <exercise>` → `workout_log`; `<area|template> workout [now]`, `start workout`, `start <template>` → `workout_start`.
2) Contains a **transfer pattern**: `transfer|move <amount> from <account> to <account>` (or `to <account>` with default account as source) → `transfer`.
3) Contains a **money amount** (§5.1) → money intent:
   1) `income` if an income keyword is present (`salary`, `paid me`, `got paid`, `received`, `income`, `refund`, `earned`, a leading `+`) or the matched category is an income category.
   2) otherwise `expense`.
   3) Exception: an amount inside a task-like sentence that begins with a task verb + money verb, e.g. "pay rent R9500 on the 1st every month" → this is a **recurring bill**: produce intent `expense` with a `repeat` field and `scheduled = true` (creates a `recurring_rule`, autopost off). "Remind me to pay…" without an amount → task.
4) Starts with `block`, `time block`, or contains `work on <project>` / `focus on <project>` with a time range, or has a time range plus a `#project` and no event keyword → `block` (focus target = that project).
5) Has a **time range** or (a time and an event keyword: `meeting`, `lunch`, `dinner`, `breakfast`, `call with`, `appointment`, `dentist`, `doctor`, `interview`, `with <Name>`, `at <place>`) → `event`.
6) Otherwise → `task`. (A task with a single time gets `start_time`; a duration if stated.)

## 5. Extractors (grammar)

### 5.1 Amount

1) Forms: `R85`, `R 85`, `r85.50`, `85 rand`, `85r`, `R1 250`, `R1,250.00`, `1.2k`, `R2k`, `85` (bare number). A bare number counts as an amount only when (a) the intent is forced to a money type, or (b) it is directly next to a category name, seed keyword, known payee or account word ("85 groceries", "coffee 45 cash", "uber 120"). Bare-number amounts are evaluated **last**, after dates, times, durations and recurrences have claimed their numbers.
2) Thousands separators: space or comma. Decimal separator: `.` (a comma followed by exactly 2 digits at the end is also decimal: `85,50`).
3) `k` = × 1000. Result in minor units. Reject > 12 digits.
4) Simple sums: `45+30` → 75.

### 5.2 Date

1) `today`, `tonight` (today + default time 19:00), `tomorrow`/`tmrw`/`tom`, `yesterday`, `day after tomorrow`.
2) Weekday names and abbreviations: bare `friday` / `on friday` → the next occurrence strictly after today (if today is Friday → next week's); `this friday` → Friday of the current week (may be today); `next friday` → Friday of next week.
3) `next week` (Monday of next week, or the configured week start), `this weekend` (Saturday), `next month` (1st), `end of month`/`month end` (last day).
4) `in 3 days`, `in 2 weeks`, `in a month`.
5) Explicit: `24 nov`, `24 november`, `nov 24`, `24/11`, `24/11/2026`, `2026-11-24`, `the 1st`, `on the 15th`. Day-first always. Without a year: the next occurrence on or after today — **except** for money intents, where a date without a year means the most recent occurrence on or before today (people log past spending).
6) Money default date = today; `yesterday`/weekday names for money resolve to the **past** ("friday" = last Friday if today is not Friday).

### 5.3 Time

1) `at 3`, `at 3pm`, `3pm`, `15:00`, `15h00`, `3:30 pm`, `at one`–`at twelve` (words), `noon`, `midnight`, `half past 3`, `quarter to 4`.
2) Named parts of day (only when no clock time is given): `morning` 09:00, `lunch`/`lunchtime` 12:30, `afternoon` 14:00, `after work` 17:30, `evening` 18:00, `tonight` 19:00. These defaults are settings.
3) Ambiguous hour without am/pm (`at 3`, `at one`): hours 1–6 → PM; 7–11 → AM; 12 → 12:00. Exception: when the text contains `gym`, `run`, `jog`, `workout` or `wake` and the hour is 4–8 → AM. If the resulting time today is already past and no date was given → move to tomorrow and add warning "Assumed tomorrow".
4) Ranges: `9-11`, `9 to 11`, `from 9 to 11:30`, `14:00–16:00`, `2pm-4pm` (am/pm of the end applies to the start when the start has none and that keeps start < end).

### 5.4 Duration

`for 30 min`, `for 1 hour`, `for an hour`, `for 1.5h`, `for 1h30`, `90m`, `2 hrs`, `for half an hour`. With a start time → end = start + duration. Stored as `duration_min` (tasks/blocks) or end time (events).

### 5.5 Recurrence

1) `every day`/`daily`, `every weekday`/`weekdays`, `every week`/`weekly`, `every monday`, `every mon and thu`, `every 2 weeks`/`fortnightly`, `every month`/`monthly`, `every month on the 1st`/`on the 1st of every month`/`on the first of every month`, `last day of every month`, `every year`/`yearly`/`annually`, `every 3 days`.
2) Optional end: `until 31 march`, `for 6 weeks`, `10 times`.
3) Output: RRULE string (see `01-architecture.md` §7) + series start (the parsed date, else the first occurrence on/after today).

### 5.6 Markers

1) `!` or `!!` at the end of a word or standing alone, or the words `important`/`high priority` → `important = 1`. `urgent`/`asap` → `urgent_override = 1`.
2) `#project` or `#tag`: matches a project name first (spaces written as `-` or omitted), else creates/matches a tag.
3) `@account` → account. `@place` on events when it does not match an account → location.
4) `remind me` at the start → task with `reminder_offset_min = 0` (the words are removed from the title). `remind me 10 min before` → offset 10.
5) Category words for money: any category name or seed keyword (see `03-finance.md` §10.4) → category. Remaining text → payee.
6) `from <account>` / `with <account>` / `on <account>` / `cash` → account for money intents.
7) `with <Capitalised Name>` in events stays in the title (no invitees are created).

### 5.7 Workout

1) `log|did <n> <exercise name>` → append a set to today's ad-hoc session for that exercise (`n` = reps; `45s`/`1 min` → seconds for hold modes). `3x12 squats` → 3 sets of 12.
2) `<area> workout` / `do <area>` / `<area> day` → open the tile preview for that area. `start workout` → start today's program workout.

### 5.8 Title cleanup

Remove claimed spans; strip leading filler (`to`, `please`, `i need to`, `remember to`, `remind me to`); strip dangling prepositions at the ends (`on`, `at`, `for`, `from`, `every`); capitalise the first letter; keep the user's original casing otherwise. If the title would be empty: money → empty payee is fine; task/event → low confidence.

## 6. Confidence

1) `high`: intent decided by an unambiguous rule, all required fields present, no warnings.
2) `medium`: a default was assumed that the user might not expect (am/pm guess, "Assumed tomorrow", bare number treated as amount, category from keyword rather than exact name). The assumed chip is shown with a dotted outline.
3) `low`: required field missing (no title for a task; no amount for a forced money intent), conflicting dates/times (end before start), or more than one amount. Save becomes Review.

## 7. Fixtures (the contract) — `core/Fixtures/nl-cases.json`

Format: `{ "now": "2026-11-25T10:00:00+02:00", "weekStart": "monday", "context": { …names… }, "cases": [ { "text": "...", "expect": { … } } ] }`. `now` is a **Wednesday**. Agents MUST implement at least these and add more (target ≥ 150 cases):

1) `85 groceries` → expense, 8500, category Groceries, date 2026-11-25, account default. medium.
2) `R1 250,50 rent yesterday from savings` → expense, 125050, Rent, 2026-11-24, account Savings.
3) `coffee 45 cash` → expense, 4500, category Eating out (keyword coffee), account Cash, payee "Coffee".
4) `salary 32000` → income, 3200000, category Salary.
5) `+500 refund takealot` → income, 50000, Refunds, payee "Takealot".
6) `transfer 2000 from cheque to savings` → transfer, 200000, from Cheque account, to Savings.
7) `uber 120 friday` → expense, 12000, Transport & fuel, date 2026-11-20 (last Friday).
8) `pay rent R9500 on the 1st of every month` → expense scheduled, 950000, Rent, RRULE `FREQ=MONTHLY;BYMONTHDAY=1`, series start 2026-12-01.
9) `netflix 199 monthly` → expense scheduled, 19900, Subscriptions, `FREQ=MONTHLY`, series start today.
10) `call sam` → task, title "Call sam", no date (Inbox).
11) `remind me to call Sam friday morning` → task, title "Call Sam", scheduled 2026-11-27, start 09:00, reminder 0.
12) `buy groceries after work` → task (no amount), title "Buy groceries", scheduled today 17:30.
13) `submit report friday !` → task, important, due 2026-11-27.
14) `gym tomorrow at 6:30 for an hour` → task (no event keyword), 2026-11-26, 06:30, duration 60, medium (AM chosen by the exercise-word exception in §5.3.3).
15) `lunch with Steven at one` → event, title "Lunch with Steven", today 13:00–14:00 (default event length 60), medium.
16) `dentist 3 dec 14:30` → event, title "Dentist", 2026-12-03 14:30–15:30.
17) `team meeting every monday 9-10` → event, RRULE `FREQ=WEEKLY;BYDAY=MO`, 09:00–10:00, series start 2026-11-30.
18) `block work on #project-a weekdays 9 to 5` → block, focus project "Project A", RRULE `FREQ=WEEKLY;BYDAY=MO,TU,WE,TH,FR`, 09:00–17:00 (end `5` resolved to 17:00 because it must follow the start).
19) `deep work thursday 2pm-4pm #work` → block (time range + `#project`, §4 rule 4), title "Deep work", 2026-11-26 14:00–16:00, focus project Work.
20) `log 20 push-ups` → workout_log, exercise Push-up, 20 reps.
21) `chest workout` → workout_start, area chest.
22) `meeting at 3 tomorrow for 30 min` → event, 2026-11-26 15:00–15:30.
23) `water plants every 3 days` → task, RRULE `FREQ=DAILY;INTERVAL=3`.
24) `at 9` (nothing else) → low confidence (no title).
25) `R50 and R70 snacks` → low (two amounts).

## 8. Acceptance checks (NLP-A)

1) All fixture cases pass in `swift test` on Windows and in CI.
2) Parsing a 100-character string takes under 5 ms on device (preview updates on every keystroke without lag).
3) Every parsed field is editable via its chip before saving; un-recognising a span returns its words to the title.
4) Nothing is created without an explicit Save.
