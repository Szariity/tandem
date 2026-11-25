# mockup.md — Tandem HTML Design Mockup (self-contained spec)

You are building a **visual mockup** of an iOS app called **Tandem**, as plain HTML/CSS/JS. Its only purpose is for the owner (Bjorn) to judge the look: tabs, screens, layouts, on his iPhone and iPad, in portrait and landscape. There is no backend and no logic: all data is hard-coded. Buttons may navigate between the mockup's own screens; nothing needs to "work".

## 0. Deliverables and how it is viewed

1) A folder `design/mockups/` containing `index.html` (the viewer) plus one HTML file per screen (§5) plus shared `tandem.css` and `demo-data.js`, and `serve.js` (a ~30-line Node static file server, port 8789, correct MIME types, `Cache-Control: no-store`). No frameworks, no build step, no external fonts/CDN — everything must work offline over LAN.
2) `index.html` is a **gallery**: a top bar with the Tandem mark (§1), a device selector (iPhone / iPad) and an orientation toggle (Portrait / Landscape) that appears when iPad is selected. Below it, a grid of thumbnails — one per screen — each rendered inside a **live device frame** (an iframe, scaled to fit the card).
3) Clicking a thumbnail opens it full-page inside a large device frame with a small toolbar: Back, iPhone ↔ iPad, Rotate (iPad only), Light ↔ Dark (dark is default).
4) **Device frames** (pure CSS, no images): iPhone = 393×852 pt viewport inside a rounded black bezel (~12 pt) with a Dynamic Island pill at top and a home-indicator bar at bottom. iPad = 820×1180 portrait / 1180×820 landscape inside a ~20 pt bezel with a home indicator. Round the frame corners (iPhone ~55 pt, iPad ~30 pt). Scale the whole framed device to fit the screen while keeping the aspect ratio — the mockup must look right on the iPad itself and on a desktop browser.
5) Every screen file renders one of three layouts picked from `?d=phone|ipad` and `?o=p|l` query params (the viewer sets them on the iframe). Phone layout is used only in the phone frame. iPad portrait and landscape share the sidebar layout but re-grid the content (§3.3). If a screen is phone-only, it may still render a sensible iPad layout — sidebar + centred column.
6) The mockup is reviewed by opening `http://<pc-ip>:8789` on the iPad; it must be legible and navigable there.
7) Status bar: draw a fake one (time "09:41" left; signal/wifi/battery glyphs as simple CSS shapes or unicode) so screens read as iOS. Do not steal vertical space beyond the island + status row.

## 1. Brand

1) Name **Tandem**. Logo: `../logo/logo.png` — a rounded "T" lettermark, cyan→violet gradient. Copy it into `design/mockups/` if the relative path is awkward. Use it on the viewer top bar, the app icon placeholder, the splash/about mock, and as the tint reference for the `brand` gradient (§2.1).
2) Voice: calm, short, plain English. Money uses `R` (South African rand): `R7,000.00`, hero figures may drop `.00`, compact cells may use `1.2k`.
3) The app covers five areas with fixed identity colours (used for tabs, accents, glows, chart primaries): **Home/brand** violet-blue · **Plan** blue · **Focus** violet · **Money** green-teal · **Train** orange.

## 2. Visual language — "Calm Glass" (the chosen direction)

This is an iOS 26/27-style **glass** look. It must feel premium, calm and dark — not gothic, not neon.

### 2.1 Colour tokens (dark, default)

```css
--bg:#0B0E14; --bg2:#0E1320; --surface:rgba(255,255,255,.055); --surface2:rgba(255,255,255,.09);
--hairline:rgba(255,255,255,.10); --hairline-top:rgba(255,255,255,.16);
--text:#F3F5F9; --text2:#A7B0C0; --text3:#6B7588;
--plan:#5B8DEF; --focus:#9B7BFF; --money:#2DD4A7; --train:#FF8A5B;
--brand1:#18A5FF; --brand2:#8B2FE8;          /* logo gradient */
--positive:#2DD4A7; --warning:#F5B544; --negative:#FF6B6B; --info:#5B8DEF;
--q1:#FF6B6B; --q2:#5B8DEF; --q3:#F5B544; --q4:#7A8496;   /* Eisenhower quadrants */
```

Light theme: `--bg:#F5F6FA`, surfaces `rgba(255,255,255,.75)`, hairlines `rgba(11,14,20,.08)`, text `#0E1320/#4A5568/#8A93A6`, module colours darkened ~15 %. Only the gallery toggle needs it — every screen must at least not look broken in light.

### 2.2 The glass recipe (apply consistently)

1) **Background**: `--bg` base + 2–3 very soft radial glows fixed to the viewport: module-coloured, ~25–35 % alpha, large blur, positioned top-left/top-right. The glow colour follows the current module (Home = brand violet; Money = green-teal at lower alpha; Train = orange; Plan = blue).
2) **Cards** (`--surface` fill): `border-radius:22px; border:1px solid var(--hairline); box-shadow: inset 0 1px 0 var(--hairline-top)`. No outer shadow on plain cards.
3) **Floating chrome** (tab bar, + button, sheets, agenda panel, mini player, toasts, pill filters): `background:rgba(20,25,38,.66); backdrop-filter:blur(22px) saturate(160%); border:1px solid var(--hairline); box-shadow:0 8px 24px rgba(0,0,0,.35), inset 0 1px 0 var(--hairline-top)`.
4) **Primary buttons**: gradient `linear-gradient(135deg,var(--brand1),var(--brand2))` (module-coloured variants allowed), 52 px tall, radius 16, semibold white text, subtle inner top highlight.
5) **Rings** (budget/focus/set progress): `conic-gradient` progress on a dim track, 10–12 px stroke, round caps, and a soft coloured `box-shadow`/`filter:drop-shadow` glow on the progress arc only. Centre icon or number.
6) **Chips/pills**: `--surface` or module-colour-at-16 % fill, capsule radius, 13 px semibold text.
7) Numbers that matter (amounts, timer, counts) use **rounded, semibold, tabular** numerals: `font-variant-numeric:tabular-nums`, weight 600–700, letter-spacing −0.5 px on large sizes.

### 2.3 Type and spacing

1) Font stack: `-apple-system,'SF Pro Display','SF Pro Rounded',Inter,'Segoe UI',Roboto,sans-serif`. Rounder feel for big figures (use `'SF Pro Rounded',Inter` with weight 700).
2) Scale: display 40·700 · title 28·700 · section 22·600 · headline 17·600 · body 17·400 · callout 15·400 · caption 13·500 · micro 11·600 uppercase +0.5px tracking (labels like "URGENT", "FOCUS 2 OF 4").
3) Spacing multiples of 4; screen side padding 20 (phone) / 28 (iPad); card inner padding 16; card gap 12.
4) Radii: cards 22 · sheets/panels 28 top · controls 14–16 · tiles 20 · timeline blocks 12 · capsules full.
5) Every interactive row ≥ 44 px tall; dividers are 1 px `var(--hairline)` inset 16 px, never full-bleed through text.
6) Micro-motion is welcome but restrained: ring fills animate once on load (~0.6 s), the focus ring may pulse gently, the now-line may glow. No parallax, no bouncing.

## 3. Shared app chrome

### 3.1 Phone chrome

1) **Tab bar**: floating capsule, inset 12 px from screen edges, glass chrome, height ~64 px + safe area. Five slots: **Home** (house) · **Plan** (calendar) · **＋** · **Money** (banknote/chart) · **Train** (figure/dumbbell glyph). The centre ＋ is a raised 56 px circle with the `brand1→brand2` gradient and a soft glow. Active tab icon takes its module colour + label; inactive = `--text3`.
2) Icons: use inline SVG or an SF-Symbols-like set drawn in CSS/SVG — simple, consistent stroke icons; no emoji, no icon fonts from CDN.
3) **Sheets** (forms, detail): bottom sheet, radius 28 top, glass, drag handle, occupying ~55–92 % of height.
4) **Module sub-nav**: under the large title, a horizontally scrollable pill row (e.g. Plan: Today · Matrix · Inbox · Calendar · Projects · Routines). Active pill = module colour at 20 % + module-coloured text.

### 3.2 iPad chrome (both orientations)

1) **Sidebar** left, ~300 px (portrait) / ~280 px (landscape), glass, full height: Tandem mark + "Tandem" at top; a prominent **＋ Capture** gradient button; nav items with module-coloured icons (Home, Plan ▾, Money ▾, Train ▾, with sub-items indented for the expanded one); Settings at the bottom. Active item = module-coloured soft fill.
2) Content area: max ~1100 px, 2–3 column card grid where a module calls for it; forms open as centred glass cards (~560 px) or a right-hand inspector column ~360 px.
3) The same screens must be browsable in BOTH iPad orientations; landscape spreads cards wider (3 columns where portrait had 2, timeline gains a day column, matrix cells get taller).

### 3.3 Layout differences to demonstrate (important — Bjorn specifically wants to see phone vs tablet differ)

1) Phone = single column, bottom tabs, sheets.
2) iPad = sidebar + grid. Plan → Today shows timeline (left ~55 %) + agenda column (right). Matrix stays a 2×2 grid but cells show more rows. Money → Budgets shows 3–4 ring cards per row. Home shows a 2-column masonry.

## 4. Demo data (use exactly; consistent across screens)

Date: **Wednesday 25 November 2026, 10:12**. User: **Bjorn**. Currency ZAR.

1) Now/next: time block **"Work · Project A"** 09:00–11:00 (in progress). Next: **"Lunch with Steven"** 12:30–13:30 (external calendar), **"Deep work"** 14:00–16:00 (block, Project A).
2) Tasks: Q1 "Submit November expense report" (due today), "Pay rent" is a bill (below); Q2 "Plan December budget", "Book dentist appointment"; Q3 "Reply to Steve about keys", "Call Sam"; Q4 "Sort old receipts". Done today: "Take out recycling".
3) Money month (Nov 2026): income R32,000.00 (salary 25 Nov, flagged "counts for December"), spent R7,532.80; budgets total R12,450 across categories: Household R7,000 spent 4,000.00 (57.1 %), Groceries R2,500 spent 1,242.30 (49.7 %), Transport R1,000 spent 620.00 (62 %), Eating out R800 spent 510.50 (63.8 %), Entertainment R450 spent 480.00 (**106.7 % over**), Subscriptions R700 spent 680.00 (97.1 %, warning). Left R4,917.20; daily allowance ≈ R819/day (6 days left; "Under pace" is true since spend is below the ~R10,375 expected by day 25). Accounts: Cheque R23,415.60 · Cash R1,240.00 · Savings R48,000.00. Today's transactions: Checkers −R412.30 (Groceries), Vida −R45.00 (Eating out), Uber −R118.50 (Transport). Upcoming bills: "Netflix R199 · 1 Dec", "Rent R9,500 · 1 Dec".
4) Focus: session running — "Project A · Deep work", Focus segment 2 of 4, 26:14 remaining; plan [27|5|26|5|26|15|27].
5) Train: today **Legs & Core** ~25 min at 06:30 (not yet done); tiles: Chest · Back · Shoulders · Arms · Legs · Glutes · Core · Full body · Cardio · Stretch ("legs trained 3 days ago"). Workout player: Squat, Level 4 of 8, 3 sets × 12, set 2 of 3 active, rest timer 00:38 after set done.
6) Sync state: green dot "Synced 2 min ago".

## 5. Screens to build (one HTML file each; all in dark glass)

Phone = required. iPad = required (both orientations) where marked ✔.

1) `home.html` ✔ — greeting "Good morning, Bjorn" + date + sync dot + settings gear; cards: Now/Next hero (glass, brand glow, "Work · Project A · until 11:00", countdown "49 min left", **Start focus** button); Today's to-dos (5 rows, quadrant colour ticks, checkboxes, "+ Add"); Money snapshot (Spent R7,532.80 vs R12,450 bar, Left R4,917.20, R819/day, − Expense / + Income buttons); Train today (Legs & Core · ~25 min · Start); Needs attention (Entertainment over budget R30 · Rent due 1 Dec).
2) `plan-today.html` ✔ — week strip (Mon 23 – Sun 29, Wed filled); vertical timeline 05:00–23:00 with the work block band 09:00–11:00 (blue soft band + "Work · Project A" + Start-focus chip), lunch 12:30 (outlined "external" style), deep-work band 14:00–16:00, task block 16:30–17:00, now-line at 10:12 red with dot; bottom agenda panel half-open ("3 tasks left today" + list + Add).
3) `plan-matrix.html` ✔ — 2×2 Eisenhower grid: headers URGENT / NOT URGENT × IMPORTANT / NOT IMPORTANT; cells Do (q1, 2 tasks), Schedule (q2, 2), Quick (q3, 2), Later (q4, 1); task chips with due badges; scope pills "Today · Week · All" + project filter.
4) `plan-calendar.html` — title row "‹ November 2026 ›", then the Day|Week|Month|Agenda segment on its **own full-width row** (never beside the title — it clips); month grid Nov 2026 (Mon-first), today ringed, item dots/chips; below, agenda for the 25th.
5) `capture.html` — sheet over dimmed Home: text field with parsed spans tinted (title / date / time); chips row (Auto·Task·Event·Expense·Income·Block·Workout); preview card; full-form link. **Context-aware**: `?ctx=` presets the default chip + example per module — `home`→Auto (event example), `plan`→Task, `plan-cal`→Event, `money`→Expense (`money-in`→Income), `train`→Workout log; caption line "Opened from {module} — defaulted to {type} · switch anytime".
6) `money-overview.html` ✔ — month selector "‹ November 2026 ›"; summary (Spent R7,532.80 big, Income +R32,000, Net +R24,467.20, "Under pace" pill); budget card (bar + R4,917.20 left + R819/day); daily spending calendar (Nov grid, intensity cells, 25th selected, income marker on the 25th); top categories list; upcoming (Netflix, Rent); floating "− Expense | + Income" pill.
7) `money-budgets.html` ✔ — Remaining | Allocation segmented; ring cards grid (6 categories as §4.3: Entertainment full red ring + "Over by R30", Subscriptions amber, rest module colours); Unbudgeted card; Allocation view may be the second mock state or a second file `money-allocation.html` (donut + available line + footnote "R32,000 of this month's income counts for December").
8) `money-transactions.html` — search + filter chips (Type·Category·Account), grouped list (Today / Yesterday / Mon 23 …) with icons, signed amounts, day totals; sticky summary strip.
9) `transaction-form.html` — sheet: Expense/Income/Transfer segment; big amount "R 45.00" + keypad; category icon grid (Groceries highlighted); account chip "Cheque"; date chips (Today·Yesterday·Pick); payee field "Vida"; Save button + "counts for next month" toggle visible only on Income state (show Expense state).
10) `focus.html` ✔ — full-screen: violet-tinted glow bg; top "FOCUS 2 OF 4 · ends 11:00"; linked title "Project A"; big countdown ring with 26:14; segment strip (27·5·26·5·26·15·27 pills); controls Stop · Pause (large) · Skip; mini linked-task checklist. Add a second state comment/file `focus-break.html` if trivial (teal-green tint, "BREAK — stand up · 04:12", Skip break / +2 min).
11) `train-today.html` — orange glow; today card "Legs & Core · ~25 min · 06:30" + Start workout; weekly dots; focus-tile grid (10 tiles, glyph + name + freshness "3 days ago"); recent sessions.
12) `train-workout.html` — player: "Exercise 2 of 6 · 08:41", Squat card (Level 4 of 8, cues list, "3 sets × 12"), set pills (2 done, 1 active with − 12 + and DONE), rest timer overlay ring 00:38 with +15 s / Skip, Easier/Harder chips, next-up preview.
13) `widgets.html` — a showcase board (not inside a device frame; a dark canvas with labelled cells). **Small widgets are true 1×1 squares** (`aspect-ratio:1`), mediums span 2 cells: Medium calendar (rolling 8-day strip — yesterday → +6 days — with dots, today highlighted, + next items below), Medium to-dos (4 rows + checkboxes + +), Small focus (ring + 26:14), Medium money quick-add (−/+ buttons), Medium money overview (ring + left/daily), Small smart-stack, two Lock Screen accessories (circular ring; rectangular "Next: Lunch 12:30"), Live Activity / Dynamic Island strip. Widget styling = same tokens, `surface` background, 14 px inner padding, one module accent each.
14) `settings.html` — grouped glass list: Profile & devices, Lock (Money only · Face ID), Notifications (per-device toggles), Defaults, **Data (Import a pack · Export · Demo data · Erase…)**, About (v0.1 + logo).
15) `money-insights.html` ✔ — range seg (Month·3mo·6mo·Year); payday countdown ring (6 days), "on track to end November +R24,930" forecast, per-day spend bars (today outlined, future dimmed), income-vs-expense 3-month grouped bars, deltas vs October, largest transactions, upcoming recurring R9,997.
16) `plan-inbox.html` — triage mode: card deck (front card "Reply to Steve about keys", two stacked behind), quadrant fast-pick row, Schedule/Done/Later actions, "up next" list, swipe hints, quick-add field pinned above the tab bar.
17) `focus-home.html` — Focus landing: adaptive Start primary with plan line (27·5·26·5·26·15·27) + "why" caption, fixed-duration chips (15/25/45/Custom) as override; stats: today 78 min, week bars, by-project, recent sessions.
18) `train-finish.html` — tick hero (train gradient) + duration/sets line, per-exercise results with rating tags, "Next time" engine decisions with reasons + "Not yet", overall rating chips, notes, Save.
19) `money-lock.html` — blurred Money behind, centred Face ID card + passcode dots, "Money is locked", scope hint caption.
20) `palette.html` — ⌘K command palette over dimmed Home: glass modal, field + `esc` hint, Top results / Actions / Go to groups, shortcut kbd hints. iPad-first.
21) `onboarding.html` — 4-step "make it mine": data choice (demo selected / import pack / empty), basics (name, currency, week start), step dots, Continue.

Where a screen is not iPad-required, still give it a reasonable iPad layout (sidebar + centred column).

## 6. Quality bar

1) It must look like a product Bjorn could love at a glance: consistent paddings, aligned grids, no placeholder lorem ipsum, no broken images, no visible scrollbars inside cards, all text legible at thumbnail size.
2) Do not use emoji for icons. Use the glyph/CSS/SVG approach consistently.
3) Every screen file is standalone-readable but shares `tandem.css` and `demo-data.js`. Keep each file small; layout via CSS grid/flex.
4) The gallery must work from `file://` too (iframes of local files are fine) — but `serve.js` is the supported path.
5) Self-check before finishing: open `index.html` in the iPhone frame and the iPad frame in both orientations and click through every thumbnail once; fix any clipping, overflow or unreadable text.
