# 09 — Design System and Screen Design

## 1. Status and process (DES-1)

1) Design is **mockup-first**: before any SwiftUI screen is styled, milestone M1 produces an HTML mockup pack per `mockup.md` in this folder (plain HTML/CSS, device frames, served by a tiny `node serve.js`, viewable on the iPad over LAN).
2) **Direction is decided** (2026-11-25): Bjorn chose the glass look — "very iOS, iOS 26/27 vibes". §3 defines it. M1 builds one direction and iterates with Bjorn until approved; final values are then written into §4 and `design/tokens.json`.
3) §4 holds concrete token values now so engineering is never blocked: all colours, type sizes, radii and spacing are consumed only through the design-token layer (`DesignSystem/Tokens.swift`), never hard-coded in views. Tuning after mockup review = changing tokens.
4) Logo: `design/logo/logo.png` (supplied by Bjorn). Keep the shapes; the colours may be re-graded to match the final theme. Generate the app icon set from it.

## 2. Brand

1) Name: **Tandem**. Idea: your money, time and body moving together. Tone: calm, capable, encouraging; never guilt-driven, never gamified-loud.
2) Mark: `design/logo/logo.png` — a rounded **"T" lettermark** in a cyan→violet gradient. The shape is fixed (Bjorn's instruction); its colours may be re-graded to match the chosen theme. Brand accent derived from it: cyan #18A5FF → violet #8B2FE8 (used as the `brand` gradient for the + button and primary actions).
3) Voice in UI copy: short, plain, second person. "R350 a day left" not "Your computed daily allowance is…". No exclamation marks except celebratory moments (level-up, session complete).
4) **Module identity colours** (constant across themes; used for tab tint, headers, charts' primary series, widget accents):
   1) Home / brand — Indigo-violet.
   2) Plan — Blue.
   3) Focus — Violet.
   4) Money — Green-teal.
   5) Train — Orange-coral.

## 3. Direction — "Calm Glass" (chosen 2026-11-25)

1) Dark-first, iOS 26/27 look: a deep navy-charcoal background with very subtle ambient gradients, and **glass** surfaces — translucency (`Material`-style blur + tint), 1 px bright hairline on the top edge, soft depth shadows only under floating chrome.
2) Floating chrome gets the most glass: tab bar, + button, sheets, agenda panel, focus mini-bar, toasts, widget-like cards on Home.
3) Large rounded numerals for figures; each module tinted by its identity colour including soft glows behind key rings/charts; restrained gradients on primary buttons only.
4) The phone and tablet versions are deliberately **different layouts**, not just scaled: phone is portrait-only with the bottom tab bar; iPad uses a sidebar + multi-column content in **both** portrait and landscape (see §5). Widgets follow the same language.
5) A light theme exists (Settings) and uses the same language on a warm near-white base; dark is the flagship look and what mockups show first.

## 4. Tokens (names are final; values are tuned after mockup review)

### 4.1 Colour — dark theme (default)

1) `bg` #0B0E14 · `bgElevated` #121722 · `surface` #171D2A · `surfaceHigh` #1F2636 · `hairline` #FFFFFF at 8 % · `scrim` #000000 at 50 %.
2) `text` #F3F5F9 · `textSecondary` #A7B0C0 · `textTertiary` #6B7588 · `textOnAccent` #FFFFFF.
3) Module: `plan` #5B8DEF · `focus` #9B7BFF · `money` #2DD4A7 · `train` #FF8A5B · `brand` #7C7BFF.
4) State: `positive` #2DD4A7 · `warning` #F5B544 · `negative` #FF6B6B · `info` #5B8DEF.
5) Quadrants: `q1` #FF6B6B · `q2` #5B8DEF · `q3` #F5B544 · `q4` #7A8496.
6) Each module/state colour has a `…Soft` variant = the colour at 16 % opacity over `surface` (chip and band backgrounds).

### 4.2 Colour — light theme

1) `bg` #F5F6FA · `bgElevated` #FFFFFF · `surface` #FFFFFF · `surfaceHigh` #EEF0F6 · `hairline` #0B0E14 at 8 %.
2) `text` #0E1320 · `textSecondary` #4A5568 · `textTertiary` #8A93A6.
3) Module/state colours darkened for contrast: `plan` #2F6BE0 · `focus` #7A56F0 · `money` #0FA47F · `train` #F06A35 · `brand` #5B5AF0 · `warning` #C98A0A · `negative` #E04848.
4) Theme setting: System (default) / Dark / Light. Accent override: user may pick the brand accent from 8 presets; module colours stay.

### 4.3 Category and project palette (12 swatches, used for categories, projects, calendars)

#FF6B6B, #FF8A5B, #F5B544, #C9D94A, #5FD068, #2DD4A7, #38C6E8, #5B8DEF, #7C7BFF, #B07BFF, #F075C4, #8A93A6. Icons are drawn in the swatch colour on its 16 % soft background circle.

### 4.4 Typography

1) Font: system **SF Pro**; numerals and big figures in **SF Pro Rounded** with `.monospacedDigit()`. No custom font files in direction A.
2) Scale (pt / weight), all using Dynamic Type text styles as the base: `display` 40 bold rounded (hero amounts, timer uses 64 rounded semibold) · `title1` 28 bold · `title2` 22 semibold · `headline` 17 semibold · `body` 17 regular · `callout` 15 regular · `caption` 13 medium · `micro` 11 semibold uppercase with +0.5 tracking (section labels).
3) Money formatting: `R7,000.00` in lists and forms; hero figures may drop cents when zero (`R7,000`); compact form in tight cells (`1.2k`). Negative/over shown with a minus sign and words, never by colour alone.

### 4.5 Spacing, radius, elevation, motion

1) Spacing scale (pt): 4, 8, 12, 16, 20, 24, 32, 40. Screen horizontal padding 20 (phone), 24–32 (iPad). Card inner padding 16. Gap between cards 12.
2) Radius: `card` 22, `sheet` 28 (top corners), `control` 14, `chip` capsule, `tile` 20, `timelineBlock` 12. Use continuous corner curves.
3) Elevation (dark): cards = `surface` fill + hairline stroke, no drop shadow; floating elements (tab bar, FAB pill, mini-bar, toasts) = `surfaceHigh` + ultra-thin material blur + shadow y 8 blur 24 black 35 %. Light: cards get shadow y 2 blur 12 black 6 %.
4) Motion: default spring (response 0.35, damping 0.85). Rings and bars animate from 0 on first appearance (0.6 s ease-out); number changes use a rolling-digit transition; checkbox completion = quick scale + strike-through draw (0.25 s); sheet detents interactive. Respect Reduce Motion (cross-fade instead).
5) Haptics: light impact on taps that change state, success notification on save/complete/level-up, warning on over-budget save, rigid tick on drag snapping.
6) Icons: **SF Symbols** only, `.fill` variants inside coloured circles, weight matched to adjacent text. Category/exercise glyph names are stored as SF Symbol names in data.

## 5. Layout system

1) **Phone**: bottom tab bar, floating style (capsule, inset 12 pt from edges), 5 slots: Home · Plan · **(+)** · Money · Train. The centre (+) is a raised 56 pt circle in the brand gradient. Selected tab icon takes the module colour with a small label.
2) Module sub-views use a **segmented scroller** under the large title (e.g. Plan: Today · Matrix · Inbox · Calendar · Projects · Routines), sticky on scroll.
3) **iPad**: `NavigationSplitView`. Sidebar: Home, Plan (expandable sub-views), Money (sub-views), Train (sub-views), then Settings at the bottom; a prominent "+ Capture" button at the top of the sidebar (⌘N with a hardware keyboard). Content area uses 2–3 column card grids; detail/edit forms appear as centred sheets (max width 560) or an inspector column on the right for item details.
4) Size-class rule: compact width → phone layout (also iPad Slide Over / narrow Split View); regular width → sidebar layout.
5) Orientation: **phone is portrait only**; **iPad supports all orientations** — sidebar collapses to a compact icon rail in landscape Split View sizes and expands to a labelled sidebar in full-width layouts, in both portrait and landscape.
6) Sheets: forms are sheets with detents (medium/large) and a grabber; destructive confirmation = action sheet; transient feedback = toast at the bottom above the tab bar with optional Undo (5 s).
7) Empty states: icon in a soft module-coloured circle, one sentence, one primary button. Loading: skeleton shapes of the final layout (local data normally appears instantly; skeletons are for first pairing pull).
8) **Gestures** (premium-feel baseline, applies to every list and card): swipe actions on every list row — leading = the positive action (task complete, bill mark-paid, transaction duplicate), trailing = Edit + destructive Delete (delete always confirms); long-press (300 ms) opens a context menu on Home cards, focus tiles, timeline items and task chips (quick actions without navigation). Swipe reveals show haptic tick at the commit point. Drag-to-reorder on sortable lists (matrix cells, home card order).

## 6. Core components (`DesignSystem/Components/`, each with a SwiftUI preview)

1) `TDCard` (title, optional trailing action, content) · `TDSectionLabel` · `TDButton` (primary gradient / secondary tinted / tertiary plain / destructive; sizes L 52, M 44, S 32) · `TDChip` (selectable, removable) · `TDSegmented` · `TDToast`.
2) `TDProgressRing` (value 0…>1, colour, line width, centre content; over-budget state draws a second lap in `negative` and a small "!" badge) · `TDProgressBar` · `TDSparkline`.
3) `TDAmountText` (Money → formatted, style: hero/row/compact, sign policy) · `TDAmountKeypad`.
4) `TDMonthSelector` · `TDWeekStrip` · `TDMonthGrid` (used by daily spending calendar, planner month, history).
5) `TDListRow` (leading icon circle, title, subtitle, trailing value) · `TDCheckbox` (animated circle; quadrant-coloured ring) · `TDTaskRow` · `TDTransactionRow`.
6) `TDTimeline` (hour grid, now-line, blocks, drag/resize) · `TDTimelineBlock` (variants: event, external, task, band, routine, workout).
7) `TDBottomPanel` (detents: peek/half/full) · `TDMiniBar` (focus mini player).
8) `TDIconPicker`, `TDColorPicker`, `TDDatePickerChips`, `TDRecurrencePicker`, `TDReminderPicker`.
9) `TDQuadrantCell` · `TDTile` (Train focus tile) · `TDSetPills` · `TDCountdownRing`.
10) Chart wrappers over Swift Charts with shared styling: `TDDonutChart`, `TDBarChart`, `TDLineChart` — rounded bar ends, 4-step gridlines in `hairline`, axis labels `caption` `textTertiary`, selection callout card, VoiceOver summaries (`accessibilityChartDescriptor`).

## 7. Key screen designs (layout intent; details in module docs)

### 7.1 Home

Large greeting ("Good morning, Bjorn") + date + sync dot. Vertical stack of cards in `00-overview.md` §6. The Now/Next card is the hero: module-coloured soft gradient background matching the item type, big title, countdown, primary button. Money snapshot uses a slim bar + three figures in a row. iPad: 2-column masonry (Now/Next and To-dos left; Money and Train right).

### 7.2 Money Overview and Budgets

Hero spent figure in `display`, pace pill beside it. Daily spending calendar cells are rounded squares with 4 intensity steps of `moneySoft`→`money`; selected day has a ring. Budgets grid: ring cards with the category icon centred in the ring, ring colour = category colour (warning/negative override near/over limit), figures beneath. Allocation donut uses the category palette with 2 pt gaps between segments and the total in the centre.

### 7.3 Plan Today

Week strip of 7 capsules (weekday letter + day number; today filled with `plan`). Timeline with left hour labels (`caption`), now-line in `negative` with a dot. Time-block bands in the block colour at 12 % with a left 3 pt rule. Agenda panel is a `TDBottomPanel` with the day's task list; its peek row shows remaining count and a + button.

### 7.4 Matrix

Four `TDQuadrantCell`s in a 2×2 grid with 8 pt gaps, each filled with its quadrant `…Soft` colour, header = quadrant name in quadrant colour (`headline`) + verb hint (`caption`) + count badge. Axis labels "URGENT / NOT URGENT" across the top and "IMPORTANT / NOT IMPORTANT" down the left in `micro`. Dragged task lifts with shadow; target cell highlights with a 2 pt border.

### 7.5 Focus timer

Full-bleed background: very dark `focus`-tinted gradient during focus; shifts to a calmer teal-green tint during breaks (animated 1 s). Centre: `TDCountdownRing` ~280 pt with remaining time 64 pt rounded monospaced; segment label above ("FOCUS 2 OF 4"); linked title above that. Segment strip below; controls row at the bottom (Stop · Pause/Resume as the large primary circle · Skip). Minimal chrome, no tab bar.

### 7.6 Train

Today card with the `train` gradient and a big Start button. Tiles: 2-column grid of `TDTile` (square, soft `train` tint, large glyph, name, "3 days ago"). Workout player: exercise name `title1`, level chip, target line in `display`, set pills, giant Done button (full width, 64 pt), rest ring overlay sliding up from the bottom. Rating chips in a row with emoji-free labels and distinct shapes/icons (feather = Easy, check = Good, flame = Hard, x-mark = Couldn't finish).

### 7.7 Capture sheet

Medium-detent sheet, text field with large placeholder "Try: 85 groceries · call Sam friday 9 · lunch with Steven at one". Recognised spans get a soft tinted background in the colour of their field type. Preview card below with chips. Type chips row above the keyboard. A mic glyph sits inside the field for on-device dictation (fills the same parser).

### 7.8 Additional screens (added 2026-11-25, mockups in `design/mockups/`)

1) **Money · Insights** — month/3m/6m/year range seg; cards: payday countdown ring, "on track to end the month" forecast, spending-over-time bars, income-vs-expense grouped bars, per-category deltas vs last month, largest transactions, upcoming recurring total. (Spec: `03-finance.md` §3.5.)
2) **Plan · Inbox triage** — card-deck mode: front card = one inbox item with quadrant fast-pick row (Do/Schedule/Quick/Later), Schedule sheet shortcut, Done, Later; swipe right = done, swipe left = schedule-or-delete; "up next" list below; quick-add field pinned above the tab bar.
3) **Focus home** — reached from Home hero / Focus card: adaptive "Start focus" primary (shows the engine's plan and a one-line "why" — e.g. segment lengths from your clean-segment average), optional fixed-duration chips (15/25/45/Custom) as override — one-tap start stays the default (FOC-1). Below: today minutes + sessions, week bars, by-project list, recent sessions. No streaks/gamification (spec §8).
4) **Train · Finish** — completion tick hero (train gradient), duration/sets/exercises line, per-exercise results with rating tags, "Next time" engine decisions with reasons and per-row "Not yet", overall rating chips, notes, Save.
5) **Money · locked** — full-screen blur over Money + centred Face ID card, passcode dots, "Money is locked" + scope hint ("Home, Plan and Train stay unlocked").
6) **Command palette** — ⌘K (keyboard) or search icon: centred glass modal, field with `esc` kbd hint, grouped results (Top results · Actions · Go to), row selection highlight, shortcut hints (⌃F start focus, ⌃D complete next to-do, ⌘1–4 modules). iPad-first; phone gets it from a search affordance.
7) **Onboarding** — 4-step flow: 1 data choice (demo pack selected / import a starter pack / start empty), 2 basics (name, currency, week start), 3 notifications per device, 4 optional lock for Money. Uses the import packs from `01-architecture.md` §12.

## 8. Widget design

1) Widgets use `containerBackground` with `surface`; one module accent per widget; `title`/`figure` hierarchy identical to in-app cards; inner padding 14.
2) Small widgets show **one** idea. Never shrink text below 11 pt; truncate with ellipsis instead.
3) Interactive controls ≥ 32 pt visual size with 44 pt hit area where the grid allows.
4) Support accented/tinted rendering (`widgetAccentable`) and Lock Screen vibrant mode (pure shape + text, no fills).
5) Mock all widgets in M1 alongside the screens.

## 9. Accessibility checklist (applies to every screen PR)

1) All text via Dynamic Type styles; layouts reflow (stack vertically) at accessibility sizes.
2) Contrast ≥ 4.5:1 for text, ≥ 3:1 for meaningful graphics, in both themes.
3) VoiceOver: every control labelled; rings/charts read values ("Groceries, R4,000 of R7,000 spent, 57 percent"); custom actions for swipe actions; drag operations have menu alternatives.
4) Colour is never the only signal (icons, labels, patterns for external events).
5) Reduce Motion and Reduce Transparency respected.
6) Minimum tap target 44×44 pt.

## 10. Deliverables in `design/`

1) `design/logo/` — `logo.png` (supplied), recoloured variants if made, exported app icon (1024 px, plus dark and tinted variants), widget glyph.
2) `design/mockups/` — the M1 mockup pack built per `plan/mockup.md`; kept current as the visual reference for agents.
3) `design/tokens.json` — the token values in §4 in machine-readable form; `Tokens.swift` (iOS) and later the Windows theme are generated from or checked against it.
