# Tandem

Personal companion app — Plan · Money · Focus · Train. Native iOS (SwiftUI + GRDB +
WidgetKit), sync server on Azure VM, Windows app later.

## Layout

1) `core/` — `TandemCore` Swift package (pure Swift, Foundation only): shared
   business logic, runs/tests on Windows and in CI.
2) `ios/` — XcodeGen project (`project.yml` is source of truth; regenerate with
   `xcodegen` inside `ios/`). `Tandem/` app target, `TandemWidgets/` widget
   extension, `Shared/` compiled into both.
3) `docs/plan/` — product spec (mirror of the plan folder; update both places).
4) `design/` — logo + mockups.
5) `dist/` — downloaded IPAs (gitignored).

## Commands

1) Core tests: `cd core && swift test` (works on Windows — Swift 6.4 installed).
2) iOS build is CI-only (no Xcode on Windows): push triggers
   `.github/workflows/ios.yml` → unsigned `Tandem.ipa` artifact
   (`gh run download -n Tandem-ipa -D dist/`).
3) Install: Sideloadly → device (free Apple ID; apps expire 7 days; re-sign to
   refresh).

## iOS specifics

1) One universal IPA (`TARGETED_DEVICE_FAMILY = 1,2`): iPhone = tab-bar layout,
   iPad = sidebar layout, chosen at runtime by size class.
2) App Group `group.com.tandem.app` shares the GRDB database between app and
   widget — free-provisioning support is R1, validated in M0; record the working
   Sideloadly options (bundle ID handling, extension signing) HERE after first
   install.
3) No APNs/iCloud/Sign-in-with-Apple/HealthKit entitlements — free signing
   cannot provide them (01-architecture.md §3).
4) User runs iPadOS in glass/clear tinted mode — widget and Live Activity
   surfaces must read well under clear/glass rendering (contrast, no reliance
   on opaque fills).
4) Deployment target iOS 17. Unsigned build via
   `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO`, `DEVELOPMENT_TEAM: ""`,
   `CODE_SIGN_STYLE: Manual`.

## M0 verification checklist (first install — record results)

1) Widget installs and shows the same counter value as the app (App Group works).
2) Widget "+" button increments and the app sees the change (write path works).
3) "Start test timer" → Live Activity counts down in Dynamic Island; at zero a
   notification arrives with the "Increment" action; the action increments the
   counter without opening the app.
4) Reinstall → data restored (server backup — later milestone; M0 accepts data
   loss but records whether the App Group container survived).

## Pitfalls

1) Repo lives at `C:\dev\tandem`, deliberately OUTSIDE OneDrive — OneDrive has
   previously reverted source files mid-build in other projects. Keep it out.
2) `.xcodeproj` is generated, not committed — run `xcodegen` after changing
   `project.yml`.
