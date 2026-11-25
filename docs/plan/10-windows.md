# 10 — Windows Client (later phase)

Not started until the iOS app has reached milestone M9 and sync is proven. This document fixes the direction so earlier work stays compatible. It will be expanded into a full spec before Windows work begins.

## 1. What must already be true (constraints on earlier milestones)

1) The sync protocol (`02-sync-and-server.md`) is platform-neutral JSON; table/column names and enums are identical on all platforms.
2) All business rules have language-neutral fixtures in `core/Fixtures/` (NL cases, Pomodoro vectors, gym progression scenarios, finance calculations, recurrence cases). The Windows implementation must pass the same fixtures.
3) Design tokens exist as `design/tokens.json`.
4) Deterministic IDs (UUIDv5 rules) are documented in the module docs and reproduced exactly.

## 2. Recommended stack (decision D12 — confirm before starting)

1) **Shell**: C# / .NET 8, WPF or WinForms host window with **WebView2**, single-file self-contained publish (`dotnet publish -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true`). This matches the .NET 8 + WebView2 + plain-web-UI pattern already proven on this machine (.NET 8 SDK installed).
2) **UI**: TypeScript + React (Vite build) rendered in WebView2, styled from `design/tokens.json`, using the iPad sidebar layout from `09-design.md` §5.
3) **Logic**: a TypeScript port of `TandemCore` (`windows/core-ts/`) verified against the shared fixtures. (Alternative considered: compiling Swift `TandemCore` for Windows and calling it from .NET — rejected for interop complexity.)
4) **Local database**: SQLite (`Microsoft.Data.Sqlite`) in `%LOCALAPPDATA%\Tandem\tandem.db`, same schema as iOS; the C# host owns the database and the sync client and exposes a small message bridge to the web UI (`chrome.webview.postMessage`).
5) **Native features in the host**: tray icon with quick capture (global hotkey, default `Ctrl+Alt+Space`) opening a small always-on-top Capture window; toast notifications (Windows App SDK / `Microsoft.Toolkit.Uwp.Notifications`); focus timer mini-window (always-on-top, draggable); start with Windows option.
6) **Widgets on Windows**: Windows 11 Widgets board requires an MSIX-packaged widget provider; treat as optional/LATER. The tray quick-capture and the focus mini-window cover the core "widget" needs.

## 3. Scope for Windows v1

1) Full parity for Money, Plan (including Matrix and timeline drag), Focus, Capture/NL, Settings, Sync.
2) Train: view program, history and ladders; the workout player is included but low priority (workouts happen on the phone).
3) Device calendars: Windows shows `external_event` rows mirrored by the iOS devices; it does not read Outlook directly in v1.
4) Keyboard-first: `Ctrl+N` capture, `Ctrl+1…4` module switch, arrow-key navigation in lists, `Space` to complete a task, `F` to start focus on the selected item.

## 4. Open items to settle when this phase begins

1) WPF vs WinUI 3 host; installer (plain exe vs MSIX).
2) Whether to share the React UI as a web companion served by the VM (would add a web client almost for free; needs an auth story for the browser).
3) Auto-update mechanism (simplest: app checks a version file on the VM and downloads the new exe).
