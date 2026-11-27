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
2) App Group `group.com.tandem.app` is dead under free signing — CONFIRMED
   2026-11-26 (M0.1 on iPad): signed profile grants zero app groups, no
   container, no renamed group. Sideloadly options used: Apple ID Sideload,
   Anisette auto — no setting changes this (server-side grant). Widgets are ON
   HOLD per D27 until a paid dev account or the §6 server fallback is chosen.
   Live Activities + local notifications DO work under free signing.
3) No APNs/iCloud/Sign-in-with-Apple/HealthKit entitlements — free signing
   cannot provide them (01-architecture.md §3).
4) User runs iPadOS in glass/clear tinted mode — widget and Live Activity
   surfaces must read well under clear/glass rendering (contrast, no reliance
   on opaque fills).
4) Deployment target iOS 17. Unsigned build via
   `CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO`, `DEVELOPMENT_TEAM: ""`,
   `CODE_SIGN_STYLE: Manual`.

## App state (2026-11-26)

1) Real app is live: Calm Glass shell (phone floating tab bar / iPad sidebar),
   Money module slice 1 on **in-memory** demo data (`MoneyStore` in
   `ios/Tandem/Money` — data resets on relaunch; GRDB persistence is the next
   slice). Money logic lives in `TandemCore` (`FinanceCalc`, `TDMoney`,
   `TDDemo` seed, `TDSuggest`) — app imports the local `core/` package.
2) Known gaps in the slice: Insights/Accounts/More are stubs; txn edits and
   new txns don't persist; no GRDB yet; no lock; capture sheet only offers
   Money actions; list rows use long-press menu (custom rows, no List swipes).

## M0 results (iPad, Sideloadly free signing, 2026-11-26)

1) App Group: DEAD — container MISSING, `embedded.mobileprovision` grants zero
   groups. In-app counter writes no-op by design (M0 had no private fallback).
2) Widget: installs and renders; "+" does nothing (no shared storage); widget
   tap deep-links into the app (works).
3) Live Activity: works on lock screen; "End test timer" kill switch added in
   M0.2 (un-ended activities sit greyed-out otherwise). Notification action
   path unverified — write target (app group) is moot anyway.
4) App DB now lives in the app's private container; widgets deferred per D27.

## Sync (2026-11-27)

1) Server: `server/sync_server.py` — Python stdlib append-only mutation log,
   opaque to payloads. Deployed on the devisin Azure VM as `tandem-sync.service`
   (`/opt/tandem-sync`, port 8420, sqlite `sync.db`). Deploy: `server/deploy.sh`.
   Key lives in `/opt/tandem-sync/.env` (`SYNC_KEY`, root 600) — read with
   `sudo grep -oP 'SYNC_KEY=\K.*' /opt/tandem-sync/.env`.
2) Client: `ios/Tandem/Sync/SyncEngine.swift` (singleton, `.environment`d).
   Every synced table has `dirty`/`updated_at`/`deleted_at`/`rev` columns from
   migration v1 — local writes stamp `dirty=1`; the engine pushes dirty rows,
   clears the flag, pulls since `sync.last_seq`, applies with LWW on
   `updated_at`. First attach (cursor 0, no dirty) hydrates via `/sync/snapshot`.
3) Config: Settings → Sync card — server URL pre-filled (public DNS name, not
   secret). The KEY is never in the binary/git: "Link this device" registers a
   /sync/claim, an admin approves via /sync/approve with the real key, the app
   polls, receives the key over TLS, stores it in the iOS Keychain. Approve
   command is in server/README.md. Engine polls every 30s + foreground + launch.
4) Connectivity: HTTPS via Caddy on :443 → `127.0.0.1:8420` (server is
   localhost-only; iOS ATS blocks plain HTTP anyway). Domain is the Azure
   free DNS label `tandem-sync.southafricanorth.cloudapp.azure.com` — pending
   Bjorn setting the label on the Public IP + opening TCP 443 (Any) in the
   NSG. Caddy auto-issues/renews the LE cert once those land.
5) NEVER touch `/opt/devisin` or restart `devisin.service` — live production bot.

## Pitfalls

1) Repo lives at `C:\dev\tandem`, deliberately OUTSIDE OneDrive — OneDrive has
   previously reverted source files mid-build in other projects. Keep it out.
2) `.xcodeproj` is generated, not committed — run `xcodegen` after changing
   `project.yml`.


## Feedback backlog (Bjorn — revisit later)

1) Train session realism: 10-min Quick sessions still suggest 4 exercises
   (e.g. prone Y-raise, Superman hold, prone W-raise, bird dog) — check whether
   the generated volume actually fits the time budget and tune slotSeconds/
   set counts with Bjorn.
