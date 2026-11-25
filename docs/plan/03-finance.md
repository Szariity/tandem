# 03 — Money (Budgeting) Module

Reference feel: Buddy (month navigation, daily spending calendar, remaining rings), with Copilot-style clean charts. Manual entry only. Read `00-overview.md` and `01-architecture.md` §6 first.

## 1. Concepts and rules

1) FIN-1 **Accounts** hold money. Types: `cash`, `cheque`, `savings`, `credit_card`, `other`. Balance = `opening_balance` + income − expenses ± transfers, computed, never stored.
2) FIN-2 **Transactions** are `expense`, `income` or `transfer`. Amounts are stored positive in minor units.
3) FIN-3 A **transfer** is ONE row with `account_id` (from) and `to_account_id` (to). It reduces the from-balance, increases the to-balance, and is excluded from all income/spending/budget totals.
4) FIN-4 **Categories** have a `kind`: `expense` or `income`. Expense transactions may only use expense categories, income only income categories. Transfers have no category. One level of nesting is allowed (`parent_id`); a parent's totals include its children.
5) FIN-5 **Budgets** are monthly limits per expense category. The selected month is global to the Money tab and persists while moving between Money sub-views (kept in the Money view model; resets to the current month on app cold start).
6) FIN-6 A **recurring rule** generates **scheduled transactions** (forecasts). A scheduled transaction never affects balances or spending until it is **posted** (becomes a real `txn`).
7) FIN-7 Month boundaries are calendar months in v1. (Custom pay-cycle periods: LATER; keep the month key as an opaque `period` string `YYYY-MM` so this can be extended.)

## 2. Calculations (implement in `TandemCore/Finance`, all unit-tested)

For a month `M`, optional account filter `A`:

1) `income(M)` = sum of income txns dated in M. `spent(M)` = sum of expense txns dated in M. `net(M)` = income − spent. Transfers excluded.
2) `spentByDay(M)` → map day → (expense total, income total, txn count). Days with no txns are absent from the map (UI shows them as empty, not zero-coloured).
3) `spentByCategory(M)` → for each category: amount, txn count, share = amount / spent(M). Shares are computed from minor units; the displayed percentages are rounded to 1 decimal and the largest is adjusted so the displayed set sums to 100.0.
4) Budget per category `c`: `limit(c, M)` = the `budget` row for (c, M) if present, else the most recent earlier month's row for c **if** that row has `repeats = 1`, else none (unbudgeted).
5) `rollover(c, M)` = if category `rollover_mode = 'none'` → 0; `'unspent'` → max(0, available(c, M−1) − spent(c, M−1)); `'both'` → available(c, M−1) − spent(c, M−1) (can be negative). Recursion stops at the first month with no budget for c or at 24 months back.
6) `available(c, M)` = limit + rollover. `remaining(c, M)` = available − spent(c, M). `pctUsed` = spent / available (if available = 0 and spent > 0 → treat as over budget, display "—%").
7) Totals: `totalBudget(M)` = Σ available over budgeted categories; `totalSpentBudgeted(M)` = Σ spent over budgeted categories; `unbudgetedSpent(M)` = spent(M) − totalSpentBudgeted(M). Show unbudgeted spending as its own line — never hide it.
8) **Daily allowance** (only for the current month): `daysLeft` = days from today to month end inclusive; `allowance` = floor(max(0, totalBudget − totalSpentBudgeted) / daysLeft). Explanation text shown under the number: "R X left across budgeted categories ÷ N days left (incl. today)".
9) **Pace**: `expectedByToday` = totalBudget × (dayOfMonth / daysInMonth). Status: `under` if spent ≤ 95 % of expected, `on_track` within ±5 %, `over` above 105 %.
10) **Projection** (current month, only when dayOfMonth ≥ 5 and at least 5 expense txns exist; otherwise show "Not enough data yet"): split spending into `fixed` (txns created by posting a scheduled transaction, plus still-unposted scheduled expenses due this month) and `variable` (everything else). `projected` = fixedPosted + fixedUpcoming + variable × (daysInMonth / dayOfMonth). Label: "Estimate based on your pace so far. Not a guarantee."
11) **Ring semantics** (FIN-8, global): ring fill = proportion **spent**. 0–84 % category colour; 85–99 % amber + "almost" icon; ≥ 100 % red, full ring, plus an "Over by R X" label. Never colour-only: always pair with the percentage text.

Worked example (must be a unit test): Household limit R7,000.00, spent R4,000.00, no rollover → remaining R3,000.00, pctUsed 57.1 %.
12) `budgetedIncome(M)` — income available to budget for month M = `income(M)` − income rows dated in M with `carry_next = 1` + income rows dated in M−1 with `carry_next = 1`. Used only by the Allocation view (§3.4), never by `income(M)` itself or by spending/budget calculations. This models Bjorn's end-of-month pay that funds the next month's budget (decision D21).

## 3. Screens

### 3.1 Money → Overview (landing)

Top to bottom:

1) **Month selector** (shared component on every Money sub-view): `‹  November 2026  ›`; tap label → month/year picker; a "Today" chip appears when not on the current month.
2) **Summary card**: Spent (large), Income, Net; pace pill (`Under pace` / `On track` / `Over pace`); small comparison "R X more/less than last month to the same day".
3) **Budget card**: horizontal progress bar total spent vs total budget, "R X left", daily allowance line. Tap → Budgets.
4) **Daily spending calendar**: month grid aligned to the configured week start. Each day cell shows the day number and compact spend (`1.2k`, `350`); background intensity in 4 steps relative to the month's highest-spend day; a small up-arrow marker when the day has income. Tap a day → Transactions filtered to that date. Empty days show only the number. Future days dimmed.
5) **Top categories**: top 5 by spend: icon, name, amount, share %, txn count. Tap → Transactions filtered to category. "See all" → Insights.
6) **Upcoming**: next 3 scheduled transactions (due date, name, amount, "Mark paid").
7) Floating actions on all Money screens: "− Expense" and "+ Income" (two-segment pill above the tab bar).

### 3.2 Money → Transactions

1) Header: month selector; summary strip (Income, Spent, Net for the current filter).
2) Search field (matches payee, notes, tags, category name; also amounts typed as numbers).
3) Filter bar chips: Type, Category, Account, Tag, Amount range, Date range (overrides month). Active filters are shown as removable chips; "Clear".
4) Sort menu: Date (default, newest first), Amount, Category, Payee.
5) List grouped by date with sticky headers (`Tue 24 Nov` + day total). Row: category icon in tinted circle, payee (fallback: category name), category · account in secondary text, amount right-aligned (expense plain, income prefixed `+` in positive colour, transfer with ⇄ icon and neutral colour).
6) Swipe left: Delete (with Undo toast). Swipe right: Duplicate. Tap: detail/edit sheet. Long-press: context menu (Edit, Duplicate, Make recurring, Delete).
7) Multi-select mode (toolbar "Select"): delete, change category, export selection.
8) Export button: CSV of the current filter (see §7).

### 3.3 Transaction form (sheet) — FIN-9: an expense must be saveable in ≤ 3 taps after the amount

1) Opens with the **amount keypad focused** (custom numeric pad with `.`/`,`, backspace, and `+ − × ÷` for quick sums; result evaluates on `=` or save).
2) Segmented type switch at top: Expense | Income | Transfer (pre-selected by the entry point).
3) Fields below the amount: Category (grid picker of icons, most-used first; suggested category pre-highlighted but **not auto-committed** unless confidence rule in §5 passes), Account (default account pre-selected), Date (default today; quick chips Today / Yesterday / pick), Payee/description (text with autocomplete from history), Notes, Tags, Repeat (opens recurring options §4).
4) Transfer: From account, To account (must differ), no category.
5) Save button always visible above the keyboard. Validation: amount > 0; category required for expense/income (if none chosen, save to the system category "Uncategorised" and flag the row with a small dot); accounts required.
6) After save: sheet dismisses, toast "Expense saved · Undo", haptic, all totals update immediately.
7) If the sheet is dismissed with unsaved input, keep it as a draft restored on next open (one draft per type, cleared on save).
8) Edit mode shows the same form plus Delete and "Created/Updated" timestamps.
9) On income transactions a toggle appears: **"Counts for next month's budget"** (`carry_next`). Default = synced setting `income_carry_default` (default ON — Bjorn's month-end pay funds the next month). Shown only for type income.

### 3.4 Money → Budgets

1) Month selector. Segment: **Remaining** | **Allocation**.
2) **Remaining**: grid of ring cards (2 columns phone, 3–4 iPad). Card: ring with category icon in the centre, name, `R4,000 / R7,000`, `R3,000 left` (or `Over by R250`), `57.1%`. Sorted by sort_order; over-budget first when "Sort by attention" is on. Final card: "Unbudgeted spending R X" (tap → transactions in unbudgeted categories).
3) **Allocation**: donut of each category's limit as a share of total budget, centre text = total budget; under it "Income available R X · Budgeted R Y · Unallocated R Z" (income basis = `budgetedIncome(M)`, §2.12; Unallocated = available − budgeted, may be negative; if the user set a manual total budget in settings, use that instead). When carried income exists for M, add a footnote line, e.g. "Includes R32,000 carried from October" and/or "R32,000 of this month's income counts for December". List below with amount and % per category; tap a row to edit the limit inline.
4) **Category budget detail** (tap a ring): big ring, limit / spent / remaining / daily allowance for this category, rollover in from last month, 6-month bar history (spent vs limit), transactions list for the month, "Edit budget" (amount, repeats monthly toggle, rollover mode, notes).
5) "Set up budgets" empty state with one-tap "Start from template" (default categories with zero limits to fill in) and "Copy last month".
6) Editing a limit for month M writes a `budget` row for (category, M). It never changes rows of earlier months.

### 3.5 Money → Insights

1) Month selector plus range switch: Month | 3 months | 6 months | Year.
2) Cards: **Spending by category** (donut; toggle Amount ↔ Count — the toggle label must state which measure is shown; tap segment filters the list below); **Spending over time** (bars: per day for Month, per week for 3 months, per month for longer); **Income vs expenses** (grouped bars per month); **Projection** (§2.10); **Compared with last month** (per-category delta list, biggest changes first); **Largest transactions** (top 5); **Upcoming recurring** (next 30 days total and list).
3) Each card has an "ⓘ" that opens a one-paragraph explanation of how the figure is calculated.
4) Empty state when there are no transactions: illustration + "Add your first expense".

### 3.6 Money → Accounts

1) List of accounts: icon, name, type, current balance; total "Net position" at top (sum of all non-archived accounts; credit cards count negative when they carry a balance owed).
2) Account detail: balance, transactions for the account, "Adjust balance" (creates an income/expense txn in system category "Balance adjustment" for the difference), edit, archive.
3) Create/edit: name, type, opening balance, colour, icon, "Include in net position" toggle, "Default account" toggle.

### 3.7 Money → More

1) **Categories**: two sections (Expense, Income); reorder by drag; create/edit (name, icon from the icon set, colour from the palette, parent, rollover mode); archive; delete only if unused.
2) **Recurring**: list of rules with next due date; create/edit; pause/resume; see §4.
3) **Export / Import**: CSV export (§7), CSV import (§8).

## 4. Recurring and scheduled transactions

1) Rule fields: type, amount, category, account (and to-account), payee, notes, recurrence (`rrule` + `series_start`, see `01-architecture.md` §7), `autopost` (0/1), `remind_days_before` (null or 0–7), `paused`.
2) Presets in the UI: Daily, Weekly, Every 2 weeks, Monthly on day N, Monthly on last day, Yearly, Custom.
3) Occurrences are virtual until touched. For each occurrence date `d` of an active rule:
   1) `autopost = 1`: when the app runs (launch, foreground, background refresh) and `d ≤ today`, post a real `txn` dated `d` and materialise a `scheduled_txn` row with `status = 'posted'`, `txn_id` set. Catch up all missed dates. Idempotency: the unique key (`rule_id`, `occurrence_date`) — check for an existing `scheduled_txn` row before posting, and derive the materialised row's `id` deterministically as UUIDv5(rule_id, occurrence_date) so two devices posting the same occurrence produce the same row, not duplicates. The posted `txn.id` is likewise UUIDv5(rule_id, "txn:" + occurrence_date).
   2) `autopost = 0`: the occurrence shows in Upcoming and on the calendar as due. Actions: **Mark paid** (opens the transaction form pre-filled, amount editable; saving posts it), **Skip** (status `skipped`), **Snooze** to another date (status stays `due`, `due_date` changed).
4) Unposted due items older than today show as "Overdue bill" in Home → Needs attention.
5) Editing a rule affects future occurrences only. Deleting a rule keeps already-posted transactions.
6) "Make recurring" from an existing transaction creates a rule starting from the next period.
7) Reminders: local notification at 09:00 local time `remind_days_before` days before the due date ("Rent R9,500 due tomorrow").

## 5. Category suggestion (no AI)

1) Maintain local table `payee_memory(payee_norm, category_id, count, last_used_at)` (synced). `payee_norm` = lowercased, trimmed, digits and punctuation stripped.
2) When the user types a payee or NL capture extracts one: exact `payee_norm` match → suggest its most-used category. Otherwise keyword match against the seed keyword map (§10.3). Otherwise no suggestion.
3) Auto-commit the suggestion only when the exact payee has been saved with the same category ≥ 3 times and no other category in the last 3 uses. Otherwise highlight it and require a tap.

## 6. Budget alerts

1) Local notification when a category crosses 85 % and 100 % of `available` (each threshold once per category per month; tracked in `setting` key `budget_alerts_sent`).
2) Evaluated after every transaction save and after every sync pull.
3) Global toggle and per-category mute in Settings → Notifications.

## 7. CSV export

1) Columns, in order: `date,type,amount,currency,category,parent_category,account,to_account,payee,notes,tags,id`.
2) `amount` is a plain decimal with `.` separator and two decimals, positive; `type` distinguishes direction. UTF-8 with BOM, RFC 4180 quoting, CRLF line endings.
3) Exports exactly the current filter/date range; file name `tandem-transactions-YYYYMMDD-YYYYMMDD.csv`; delivered through the iOS share sheet.
4) Test: sum of exported expense amounts equals the on-screen Spent total for the same filter.

## 8. CSV import (SHOULD, milestone M8)

1) Pick a file → preview first 20 rows → map columns (date, amount, description; optional category, account) → choose date format and whether negative amounts mean expenses → dry-run summary (N to import, N duplicates skipped) → import.
2) Duplicate rule: same date + amount + normalised payee + account already exists.
3) Imported rows get `source = 'csv'`.

## 9. Tables (all carry the sync columns from `01-architecture.md` §6.9)

1) `account`: `name TEXT`, `type TEXT`, `currency TEXT`, `opening_balance_minor INTEGER`, `color TEXT`, `icon TEXT`, `include_in_net INTEGER`, `is_default INTEGER`, `archived INTEGER`, `sort_order REAL`.
2) `category`: `name`, `kind TEXT` (`expense|income`), `parent_id TEXT NULL`, `icon`, `color`, `rollover_mode TEXT` (`none|unspent|both`), `is_system INTEGER` (Uncategorised, Balance adjustment — cannot be deleted/renamed), `archived`, `sort_order`.
3) `txn`: `type TEXT`, `amount_minor INTEGER`, `currency TEXT`, `date TEXT` (local date), `time TEXT NULL` (`HH:mm`), `category_id TEXT NULL`, `account_id TEXT`, `to_account_id TEXT NULL`, `payee TEXT`, `notes TEXT`, `tags TEXT` (JSON array of tag ids), `source TEXT` (`manual|recurring|csv|nl|widget`), `rule_id TEXT NULL`, `carry_next INTEGER NOT NULL DEFAULT 0`. Indexes: `(date)`, `(category_id, date)`, `(account_id, date)`.
4) `budget`: `category_id`, `period TEXT` (`YYYY-MM`), `limit_minor INTEGER`, `repeats INTEGER` (1 = carries forward to later months until overridden), `notes`. Row id is deterministic: UUIDv5(category_id, period) so two devices creating the same month's budget converge. Unique `(category_id, period)`.
5) `recurring_rule`: fields in §4.1 plus `name`.
6) `scheduled_txn`: `rule_id`, `occurrence_date TEXT`, `due_date TEXT`, `status TEXT` (`due|posted|skipped`), `txn_id TEXT NULL`.
7) `payee_memory`: §5.
8) `tag`: `name`, `color` (shared with Planner).

## 10. Seed data (created on first launch, with deterministic IDs = UUIDv5 of a fixed namespace + name, so two fresh devices do not create duplicates)

1) Accounts: Cash, Cheque account (default).
2) Expense categories (icon names are SF Symbols): Rent `house.fill`, Household `sofa.fill`, Groceries `cart.fill`, Eating out `fork.knife`, Electricity `bolt.fill`, Water & rates `drop.fill`, Internet & phone `wifi`, Insurance `shield.fill`, Transport & fuel `fuelpump.fill`, Health `cross.case.fill`, Entertainment `gamecontroller.fill`, Subscriptions `repeat`, Lifestyle `sparkles`, Clothing `tshirt.fill`, Gifts `gift.fill`, Savings `banknote.fill`, Other `ellipsis.circle.fill`, Uncategorised (system) `questionmark.circle`.
3) Income categories: Salary `briefcase.fill`, Side income `hammer.fill`, Refunds `arrow.uturn.left.circle.fill`, Other income `plus.circle.fill`, Balance adjustment (system) `slider.horizontal.3`.
4) Keyword map for suggestions (seed, editable later): groceries ← checkers, pick n pay, pnp, woolworths, woolies, spar, shoprite, food lovers; eating out ← uber eats, mr d, kfc, mcdonalds, nandos, steers, restaurant, coffee, vida; transport & fuel ← engen, shell, bp, sasol, caltex, uber, bolt, petrol, fuel; subscriptions ← netflix, spotify, showmax, youtube, apple, disney; electricity ← eskom, prepaid, electricity; internet & phone ← vodacom, mtn, telkom, cell c, rain, fibre, afrihost; health ← dischem, dis-chem, clicks, pharmacy, doctor, dentist.

## 11. Acceptance checks (FIN-A)

1) From Home, adding "R85 groceries" takes: tap "− Expense", type 85, tap Groceries, tap Save.
2) Daily calendar cell totals equal the sum of that day's expense txns; the month's cells sum to Spent.
3) A transfer Cheque → Savings changes both balances and leaves Spent, Income, budgets unchanged.
4) A rule "Rent monthly on the 1st, autopost off" shows as due, does not change Spent until Mark paid; after Mark paid it does, exactly once, even if both devices were offline and each marked/auto-posted it.
5) Setting Groceries limit R5,000 in November with repeats on shows R5,000 in December; editing December to R5,500 leaves November at R5,000.
6) Overspending shows a red full ring and "Over by R X".
7) Changing month on Overview and switching to Transactions keeps the same month.
8) CSV export total equals the on-screen total for the same filter.
