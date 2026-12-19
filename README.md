<p align="center">
  <img src="SwitchTab/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-256.png" alt="SwitchTab app icon" width="128" />
</p>

<h1 align="center">SwitchTab</h1>

<p align="center">
  <strong>A free, open-source macOS app and window switcher with keyboard shortcuts and window previews.</strong>
</p>

<p align="center">
  <a href="https://switchtab.royjen.com/">Website</a> ·
  <a href="https://github.com/sonim1/switchtab/releases/latest">Download</a> ·
  <a href="#installation">Installation</a>
</p>

---

## Installation

Current downloads require **an Apple silicon Mac running macOS 14 or later**.
No Xcode or Swift toolchain is needed to use the app.

With [Homebrew](https://brew.sh/):

```bash
brew install --cask sonim1/tap/switchtab
```

Or [download the latest signed and notarized DMG](https://github.com/sonim1/switchtab/releases/latest),
open it, and drag SwitchTab to Applications. Open SwitchTab and grant Accessibility
permission for switching. Screen Recording is optional and enables window previews.

[See SwitchTab in action](https://switchtab.royjen.com/#how-it-works) or read
[how to switch between apps and windows on Mac](https://switchtab.royjen.com/guides/switch-windows-on-mac/).

### Install with AI

Copy this prompt into a coding agent with **local terminal access** on your Mac.
Chat-only tools cannot install apps. You still approve macOS permissions yourself.
[Open the plain-text prompt](https://switchtab.royjen.com/install-with-ai.txt).

```text
Install SwitchTab on this Mac using local terminal access. If you cannot run local commands, say so instead of claiming installation succeeded.

1. Confirm macOS 14 or later and Apple silicon hardware (including when the terminal runs under Rosetta). Stop and explain if this Mac is unsupported.
2. Read the official README at https://github.com/sonim1/switchtab and resolve the current stable release at https://github.com/sonim1/switchtab/releases/latest. Use only the official sonim1/switchtab release or sonim1/tap Homebrew cask.
3. Check for an existing SwitchTab installation first. Report its version and ask before updating or replacing it. Preserve its settings.
4. If Homebrew is already available, run: brew install --cask sonim1/tap/switchtab
Do not install Homebrew, Xcode, or a Swift toolchain just for this app.
5. Without Homebrew, download the stable DMG and its matching .dmg.sha256 file from that same official release into a temporary directory. Verify SHA-256 before mounting read-only. Before copying, run the signature and notarization checks in step 6 on the mounted app. Stop if either fails. Copy the verified app to /Applications if no installation exists. If access is denied, ask me to drag it there. Eject only the image you mounted.
6. For either installation method, set APP to the installed SwitchTab.app path. Verify the official signing team and bundle with codesign --verify --deep --strict -R='anchor apple generic and identifier "com.royjen.switchtab" and certificate leaf[subject.OU] = "28YQ9VM8TL"' "$APP" and check notarization with spctl --assess --type execute "$APP". Open the app only after both checks pass. Report its version and whether its process is running. Confirm switching after my permission and shortcut check.
7. Ask me to approve Accessibility in System Settings > Privacy & Security > Accessibility, then test my switching shortcut. Screen Recording is optional for window previews. Never grant permissions automatically.
8. Do not use sudo, remove quarantine, disable Gatekeeper, change security settings, or request passwords in chat. Report the installed version, path, verification results, and any remaining manual steps.
```

## What SwitchTab Does

SwitchTab provides two focused switching modes:

- Press <kbd>Command</kbd>+<kbd>`</kbd> to move between windows in the current
  application, with live previews when Screen Recording permission is available.
- Press <kbd>Command</kbd>+<kbd>Tab</kbd> to move between applications with
  compact icons and a caption for the selected app.

Both shortcuts can be enabled, disabled, and changed independently in
Settings > Shortcut. If macOS refuses the reserved current-window default,
SwitchTab falls back to
<kbd>Option</kbd>+<kbd>Control</kbd>+<kbd>`</kbd>.

Open **How to Use** from the menu bar, or **Settings > Practice**, to see the
shortcuts currently registered, including any fallback. Start Practice returns
to your previous app; a window switch completes the practice only after the
exact selected window's focus is verified. The guide can be skipped and reopened.
When both modes are registered, it also explains how to move between the app and
window lists while keeping the original shortcut modifiers held.

Minimized windows show a restore indicator; choosing one restores it. Preview
placeholders distinguish loading, unavailable captures, and missing preview
permission. The local About dashboard counts window-shortcut uses, including
repeated presses and cancelled selections, rather than successful focus changes.

To report a problem or suggest a change, open **About SwitchTab > Contact Support**
from the menu bar. When you select **Send**, SwitchTab sends your email address
and message to admin@royjen.com along with the app name, version, build number,
macOS version and processor architecture. Window titles, previews and usage
counts stay on your Mac.

Fresh installations enable both switching modes by default. Existing
installations preserve an explicit previous application-switcher choice; when
no previous choice can be detected, application switching remains disabled.
When enabled, <kbd>Command</kbd>+<kbd>Tab</kbd> moves forward,
<kbd>Command</kbd>+<kbd>Shift</kbd>+<kbd>Tab</kbd> moves backward, and releasing
Command activates the selected app. Turning the setting off or quitting
SwitchTab restores the native switcher.

In either switcher, keep holding <kbd>Command</kbd> (or the modifiers you
used to open it). Press <kbd>1</kbd> through <kbd>9</kbd> on the number row
to highlight that position, or <kbd>0</kbd> for the tenth item. Release the
modifiers to switch or press <kbd>Esc</kbd> to cancel. An empty position
leaves the selection unchanged.
Custom switching shortcuts take precedence over number selection.

Only the selected application shows its name. When Accessibility reports two or
more standard windows for that app, the caption also shows the window count.
Arrow keys move through the same selection grid, and
<kbd>Command</kbd>+<kbd>Q</kbd> asks the selected app to quit normally while the
switcher stays open; the tile disappears only after that app exits.

Accessibility permission is required for window focus and application
switching. Screen Recording is required only for window previews, not for
application icons or names. If Cmd-Tab interception is unavailable, SwitchTab
keeps the setting saved, shows recovery guidance, and leaves native Cmd-Tab
working.

## Free Forever

SwitchTab is free, and it stays free. There are no ads, no in-app purchases, no
subscription, and no paid Pro tier — every feature is available to everyone,
with nothing held back behind a paywall.

The app bundles no advertising SDK and has no third-party runtime dependency
other than Sparkle, which is present only in the direct-distribution build so it
can deliver updates.

## Requirements

- macOS 14.0 or later
- Apple silicon for the published DMG and Homebrew cask
- To build from source: Swift 6 toolchain or Xcode with Swift 5.10+

## Quick Start

Open `SwitchTab.xcodeproj` in Xcode, select the `SwitchTab` scheme, then use
`Product > Build` or `Product > Test`.

For command-line development:

```bash
swift build
swift test
```

## Documentation

- [Landing page](https://switchtab.royjen.com/) ([source](docs/index.html)) — an interactive visual introduction to the app and window switching workflow
- [Changelog](CHANGELOG.md) — user-facing changes grouped by release
- [Development](docs/development.md) — local setup, build, test, and verification
- [AI context and verification](docs/AI_CONTEXT.md) — current architecture, invariants, and compact macOS QA guidance
- [Project history](docs/PROJECT_HISTORY.md) — task-selective decisions, rationale, changed requirements, and release evidence
- [Direct distribution](docs/direct-distribution.md) — generated Sparkle workspace and signed DMG builds
- [Update hosting](docs/update-hosting.md) — Cloudflare R2, Sparkle publishing, and local fallback operations
- [Release workflow](docs/release-workflow.md) — versioning, GitHub releases, Homebrew integration, and recovery
- [Repository maintenance](docs/repository-maintenance.md) — dependency, security, and verification state
- [Website operations](docs/site-operations.md) — search visibility, Cloudflare analytics and the shared three-site runbook

## License

SwitchTab is available under the [MIT License](LICENSE.md).
