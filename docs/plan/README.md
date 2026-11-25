# Tandem — Planning Docs

Tandem is one personal app that runs your **money, time and training** together: budgeting, planner/to-dos (Eisenhower matrix), adaptive Pomodoro focus timer, and an adaptive bodyweight gym coach. iOS (iPhone + iPad) first, Windows later, synced through a self-hosted server on an Azure VM.

These documents are the specification. They are written for AI coding agents: follow them literally, do not invent scope, and when something is marked **OPEN** stop and ask the product owner (Bjorn) instead of guessing.

## Reading order

1) `00-overview.md` — umbrella: product, scope, navigation, glossary, how the modules connect. Read first, always.
2) `01-architecture.md` — tech stack, repo layout, build/sideload pipeline, local database conventions, testing.
3) `02-sync-and-server.md` — Azure VM server, sync protocol, conflict rules, auth, backup.
4) `03-finance.md` — budgeting / money module.
5) `04-planner.md` — tasks, Eisenhower matrix, calendar, time blocks, routines.
6) `05-focus-pomodoro.md` — adaptive Pomodoro timer.
7) `06-gym.md` — adaptive bodyweight workout module.
8) `07-natural-language.md` — rule-based (non-AI) natural language capture for all modules.
9) `08-widgets-notifications.md` — iOS widgets, Live Activity, notifications, deep links.
10) `09-design.md` — visual design system, layouts, components, mockup-first process.
11) `10-windows.md` — Windows client (later phase).
12) `11-roadmap.md` — milestones, build order, definition of done.
13) `12-decisions-and-open-questions.md` — decisions already made (do not relitigate) and questions still open.
14) `mockup.md` — self-contained spec for the HTML design mockup. Hand this one file to whichever AI builds the mockup; it does not need the other documents.

## Rules for agents working from these docs

1) A milestone in `11-roadmap.md` is the unit of work. Build one milestone at a time, in order, and meet its acceptance checks before moving on.
2) Requirement IDs (`FIN-12`, `PLN-7`, `FOC-3`, `GYM-9`, `NLP-4`, `WID-2`, `SYN-5`, `DES-1`) are stable. Reference them in commits and tests.
3) "MUST" = required for the milestone. "SHOULD" = do unless it costs significant complexity; if skipped, say so. "LATER" = explicitly out of scope until the roadmap says otherwise.
4) All business logic (money maths, recurrence, parsing, Pomodoro planning, gym progression) lives in the pure-Swift `TandemCore` package with unit tests. UI never re-implements logic.
5) Never use floating point for money. Never store a local time without a time zone rule (see `01-architecture.md` §6).
6) If a doc and another doc disagree, `12-decisions-and-open-questions.md` wins, then `00-overview.md`, then the module doc. Report the contradiction.
7) List formatting convention in this project: numbered lists use `1)`, `2)`, `3)`.
