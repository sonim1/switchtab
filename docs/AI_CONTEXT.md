# SwitchTab AI Context

## Product and Platform

- SwitchTab is a native macOS menu-bar utility for keyboard-first window and application switching.
- The supported platform is macOS 14 or later. The codebase uses Swift 6, with Swift 5.10 or later as the package-tools baseline.
- `Package.swift` exposes the model/service code as the `SwitchTab` library and `SwitchTabTests` test target. `SwitchTab.xcodeproj` builds the complete macOS app.
- The product is free: no ads, purchases, subscription, analytics SDK, account, or remote service is required for switching.

## Current User Experience

- Current-app window switching defaults to Command-Backtick. If macOS refuses that reserved shortcut, SwitchTab can register Option-Control-Backtick as a fallback.
- Application switching defaults to Command-Tab. Fresh installs enable both switchers; upgrades preserve an explicit legacy application-switcher choice and otherwise leave application switching off.
- Each mode can be enabled or disabled independently and assigned its own shortcut in Settings > Shortcuts. Shift reverses traversal for the active shortcut.
- Holding the shortcut modifier opens the overlay and repeated presses advance selection. Releasing the modifier confirms the selected window or application; clicking an item confirms it immediately.
- In either open overlay, a top-row digit with the session’s held release modifiers highlights positions 1–9 or 10 (0) in list order. An unavailable position keeps the current selection. Active and alternate shortcut keys retain priority. Release confirms and Escape cancels.
- While the modifier stays held, the other mode's key hands the same session to that mode. From application mode it lists the windows of the highlighted application; from window mode it returns to the application list, resumes the application that was left, and advances one step (Shift reverses). The alternate mode is matched on key code alone and only while that mode is enabled and registered.
- Window mode shows standard windows for the current application, including minimized windows that restore on selection. Application mode shows eligible running applications in a compact icon strip.
- Empty window discovery shows a brief, mouse-transparent notice after the Accessibility permission check. A failed application-to-window handoff still retains the selected application and held-modifier session.
- In application mode, only the selected app shows its centered name below the icon. Its blue selection outline covers the icon tile, not the caption. A window count appears only for apps with at least two standard windows.
- Arrow keys follow the overlay's visual grid. Escape cancels. Command-Q in application mode asks the selected app to quit normally; its tile remains until the process exits.
- Overlay size is user-adjustable. Window thumbnails load on demand for selected and visible tiles without moving selection; unavailable previews keep the existing icon placeholder.
- Menu bar > How to Use and Settings > Practice show actually registered shortcuts, including the window fallback, and teach the held-modifier mode handoff only when both modes are registered. Practice hides Settings and returns to the previous app; completion requires a successful focus request followed by observing the exact selected window in the active owner app. Cancellation, registration/permission changes, a failed focus, or stale verification cannot complete it. The guide is skippable and keeps completion locally.
- Verified Practice completion shows a brief confirmation without reopening Settings. Both feedback messages use a nonactivating panel that cannot become key/main, auto-dismiss after three seconds, and request an accessibility announcement once per visible notice. Starting a new successful presentation or opening Settings/Practice dismisses feedback.
- Window tiles identify minimized windows and explain restoration. Fixed thumbnail bounds contain loading, unavailable-preview, and permission-blocked labels; preview loading metadata mirrors the bounded request queue and active batch.
- About labels the existing local window-shortcut counter as Window Shortcut Uses. It counts handler invocations, including repeats and cancelled selections; existing storage keys and historical values remain unchanged.

## Architecture

- `SwitchTab/AppDelegate.swift` is the composition root. It owns stores, permission state, hotkey registration, overlay presentation, sessions, and activation handoff.
- `SwitchTab/SwitchTabApp.swift` declares the menu-bar app and replaces the default Command-comma action with SwitchTab's custom settings window.
- `SwitchTab/Models/` contains switcher modes, shortcut values/configurations, application/window items, session state, ordering, and overlay-size values.
- `SwitchTab/Services/HotkeyService.swift` handles the current-app window shortcut. `ApplicationSwitchingHotkeyController.swift` handles application shortcut interception and restores native behavior when it is inactive.
- `AccessibilityWindowProvider.swift` and `RunningApplicationProvider.swift` discover window and application candidates. Filtering policy belongs with discovery/presentation logic, not in SwiftUI views.
- `WindowFocusService.swift` focuses windows; `ApplicationActivationService.swift` activates applications without making SwitchTab the lasting frontmost app.
- `WindowThumbnailService.swift` uses ScreenCaptureKit for previews with one capture in flight, bounded request batches, and an LRU memory cache. `ApplicationIconStore.swift` loads application icons without Screen Recording permission.
- `SwitcherSession.swift`, `SwitcherPresentationSnapshot.swift`, and the overlay state/presentation types hold stable selection while asynchronous content changes.
- `SwitcherRecencyStore.swift` persists separate most-recently-used orderings for window and application modes. `SwitcherModeSwitchMemory.swift` holds one session's per-mode highlight so a mode switch resumes instead of restarting.
- `SwitchTab/UI/Overlay/`, `UI/Settings/`, `UI/MenuBar/`, `UI/Permissions/`, and `UI/About/` own presentation only; reusable behavior should remain SwiftPM-visible in Models or Services.

## Durable Invariants

- Disabling either mode unregisters only that mode. Disabling application switching or quitting SwitchTab must return Command-Tab to macOS immediately.
- If application shortcut interception cannot be installed, keep the saved preference, explain the registration problem, and leave native Command-Tab untouched.
- Opening the overlay does not commit a choice. Commit happens on modifier release or direct click; cancellation must not change focus or MRU order.
- A confirmed window choice focuses that exact window. A confirmed application choice activates the selected application and hands focus away from SwitchTab.
- Application confirmation allows one window-order check after 120 ms: raise only the same existing, non-minimized focused window if the selected app is still active and another app's normal window overlaps it from above. Skip when a selected-app window is already frontmost or identity is unavailable; cancel on a new switch, activation away, or new key/mouse/scroll input. Never create, restore, or choose an alternate window for this correction.
- Window and application MRU histories remain independent. Failed or cancelled activations do not promote an item.
- A mode switch keeps the panel, event tap and original held modifiers. The destination key cycles with those modifiers, even when the two shortcuts are configured differently. A reverse invocation uses the modifiers of its actual registered binding. A refused handoff preserves the live session and its background work. Resume memory is cleared on dismissal.
- Selection identity is stable across thumbnail/icon updates and candidate refreshes. Presentation updates must not cause panel-height or tile-position jumps.
- Overlay VoiceOver focus follows explicit selection generations through native tile buttons after layout in a key panel. Metadata refreshes must not steal focus. Accessibility traversal starts at the initial selection and wraps forward, remaining fixed until a new presentation or item-identity sequence; visual order is unchanged. Close controls remain AX-exposed without taking ordinary keyboard focus.
- Window discovery batches AX role, subrole, title, and minimized reads when the target supports it, falling back to individual reads without changing inclusion.
- A minimized standard window may report the `AXDialog` subrole. Include it only when its role is `AXWindow` and its minimized state is confirmed; visible dialogs, sheets, and unknown panels remain excluded from discovery and counts.
- Application window-count enrichment stops between apps when superseded, dismissed, or switched to window mode. An AX query already in progress can finish. The overlay accepts results only for its current application presentation.
- Thumbnail work is demand-driven and bounded: selected items precede visible items, capture stays serial, pending work is capped, and cached encoded/decoded image cost is evicted by LRU. Dismissal and generation changes discard stale work while retaining completed entries; warning pressure trims the cache and critical pressure clears it.
- Thumbnail cache reuse lasts for the SwitchTab process lifetime and is bounded to 16 entries or 24 MiB (warning trim: 8 entries or 12 MiB). A later presentation may reuse a visible window’s preview only when the resolved capture ID, owner PID, and displayed title still match. Unresolved and minimized windows use the icon placeholder. Failed recapture drops the previous image. Normal dismissal preserves eligible entries; observed Screen Recording denial, confirmed window destruction, owner-process termination, SwitchTab termination, and critical pressure clear the affected cache entries.
- Selected demand can recapture a successful preview evicted during the current presentation; visible demand does not repeat completed work, and failed captures stay suppressed until the next generation.
- SwitchTab's local Points of Interest signpost payloads exclude window titles, application names, and explicit PID fields; Instruments trace containers may still include system process metadata for the emitter.
- In application mode, unselected tiles do not reserve caption space beyond the stable shared layout; the selected caption is centered below its icon.
- Only standard user-facing windows count toward application badges. Hide the badge for zero or one window.
- Accessibility denial must degrade safely; never consume a replacement shortcut when SwitchTab cannot complete its switching action.
- Match existing Swift concurrency isolation. Do not silence isolation failures with `@unchecked Sendable` or `nonisolated(unsafe)`.

## Permissions and Privacy

- Accessibility permission is required to enumerate/focus windows and to complete application switching. Permission state and recovery are coordinated by `PermissionService.swift` and the Permissions UI.
- Screen Recording permission is optional and used only for live window previews. Without it, switching still works with metadata/placeholders.
- Application names and icons do not require Screen Recording permission.
- Permission recovery opens the relevant System Settings destination and waits for activation/state changes; it must not busy-poll or trap the user in a modal flow.
- Do not add telemetry, upload window metadata, or broaden entitlements without an explicit product decision.

## Settings and Persistence

- `ShortcutSettingsStore.swift` persists a versioned configuration for both modes in `UserDefaults`, including enabled state, physical key code, modifiers, usability, and last valid value.
- Shortcut changes are validated for a modifier, duplicate physical keys, and registration availability. Save/register operations are transactional: a failed replacement rolls back to the last working registration.
- Defaults are Command-Backtick for current-app windows and Command-Tab for applications. Their reverse variants add Shift.
- `ApplicationSettingsStore.swift` persists launch-at-login, menu-bar visibility, overlay size, update-check preferences, and migration state.
- Registration errors are persisted per mode so Settings can explain why a saved shortcut is not active.
- Settings cancels shortcut recording when its window loses key focus, closes, or hides for Practice, restoring enabled global shortcuts.
- Settings and About share AuxiliaryWindowActivationPolicyCoordinator. Owner membership is idempotent; the first owner makes the app regular and the last close returns accessory. Their normal-level panels remain visible on deactivation.
- Settings hides the permission status pill while both permissions are healthy. A previews-only missing state explicitly says window switching remains available; recovery instructions are visible inline.

## Updates and Releases

- The checked-in Xcode project is Sparkle-free. `scripts/build-direct-distribution.sh` creates a separate Sparkle-enabled workspace under `.build/direct-distribution/`.
- Direct releases are signed and notarized, then published as immutable versioned DMG, checksum, manifest, and appcast assets. R2 publication uses conditional writes; GitHub Releases and Homebrew are downstream consumers.
- Contributors prepare versions with `scripts/prepare-pr-version.sh` after committing a release-relevant change. Read-only PR CI checks the exact head against its base and release labels. Default is a patch bump; `release:minor` or `release:major` labels select a larger bump. Documentation-only changes do not change the product version or trigger a release.
- The exact landing-test paths `scripts/tests/landing-contract-test.sh` and `scripts/tests/agent-install-contract-test.sh` share that exemption. Other scripts, workflows, and mixed app changes remain release-relevant.
- Never commit signing, notarization, R2, Sparkle, GitHub, or Cloudflare credentials. Keep the existing split between local keychain profiles and CI's temporary keychain.
- Signing and publishing use the `release-signing` Environment; automatic tagging and Homebrew notification use the separate `release` Environment with only the GitHub App key. Restrict production deployment refs and keep release tags immutable. Require the secret-free `secret-scan` check alongside `verify` after enabling the scanner workflow and confirming its exact successful pull-request check name.
- Live procedures are authoritative in `docs/direct-distribution.md`, `docs/update-hosting.md`, `docs/release-workflow.md`, and `docs/repository-maintenance.md`.

## Verification

Run fast library verification:

```bash
swift build
swift test
```

Run the complete unsigned app build when Xcode is available:

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project SwitchTab.xcodeproj -scheme SwitchTab \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  CODE_SIGNING_ALLOWED=NO build
```

For documentation/release-tooling changes, run every contract and syntax check:

```bash
for test_script in scripts/tests/*-test.sh; do bash "$test_script"; done
for script in scripts/*.sh scripts/tests/*.sh; do bash -n "$script"; done
SPARKLE_PUBLIC_ED_KEY=dummy scripts/build-direct-distribution.sh --prepare-only
```

- A successful build proves compilation, not macOS permission-dependent behavior. Runtime claims require testing the built app with Accessibility permission and, for previews, Screen Recording permission.
- Manual switching checks should cover Finder, Safari, and another multi-window app; forward/reverse traversal; release and click confirmation; Escape cancellation; both permission states; shortcut enable/disable; and restoration of native Command-Tab.
- New model/service behavior belongs in `SwitchTabTests/`. Legacy static `run()` suites each have a named XCTest method in `SwitchTabTests/TestRunner.swift`, so failures and filtered runs identify the functional suite; native `XCTestCase` methods are auto-discovered.
- `docs/native-product-qa.md` covers nonshipping view-state/owned-window fixtures and bounded System Events scenarios. Tile AX identifiers reuse existing model IDs; selected traits/values must follow the same session state as the visual selection. Native tests must validate exact owned targets and restore their changes.

## Documentation Routing

- Read this file before repository work; it is the compact statement of current truth.
- Read only the relevant feature section of `docs/PROJECT_HISTORY.md` when a task needs prior decisions, rationale, changed requirements, superseded approaches, or release evidence.
- Use `README.md` for public product behavior and setup. Use the focused live runbooks under `docs/` for development, distribution, updates, release operations, and maintenance.
- Prefer current source, tests, and live runbooks over historical conclusions when they disagree. Exact retired plans remain recoverable from Git using the archive index in `docs/PROJECT_HISTORY.md`.
