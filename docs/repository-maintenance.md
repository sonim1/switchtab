# Repository Maintenance

Checked: 2026-08-02

## Current Source Of Truth

- `README.md`: user-facing project overview, requirements, quick start, and
  documentation index.
- `docs/development.md`: local build, test, and app-target verification.
- `docs/direct-distribution.md`: generated Sparkle workspace and signed DMG
  builds.
- `docs/update-hosting.md`: Cloudflare R2 setup, Sparkle publishing, and local
  fallback operations.
- `docs/release-workflow.md`: pull-request versioning, automated releases,
  Homebrew integration, and recovery.
- `docs/AI_CONTEXT.md`: compact current source layout, invariants, verification
  commands, and manual macOS QA guidance.
- `docs/PROJECT_HISTORY.md`: task-selective decisions, rationale, changed
  requirements, superseded approaches, and release evidence.
- `BLOCKERS.md`: validation that requires user-controlled macOS permissions,
  release credentials, or approval for live external mutations.

The checked-in app implements independently enabled and configurable
current-app window and application switching. Fresh installs enable both modes
with Command-backtick and Command-Tab; upgrades preserve explicit legacy state
and keep application switching off when no prior choice is detectable. The
application mode uses a dedicated Accessibility-backed EventTap and separate
application MRU. Its overlay shows compact icons with metadata only for the
selected app, while window thumbnails and their Screen Recording path remain
unchanged.

No `gbrain` or similarly named brain/context file was found in the repository
scan.

## Dependency State

- `Package.swift` has no external SwiftPM dependencies.
- `scripts/build-direct-distribution.sh` injects Sparkle only into a generated
  direct-distribution workspace under `.build/direct-distribution/`.
- The generated distribution workspace pins Sparkle 2.9.6 at
  `ac2def288cbff5cfc7df3ffef6abdf45b72bcb0a`:
  https://github.com/sparkle-project/Sparkle/releases/tag/2.9.6
- `package-lock.json` locks the repository release tooling to Wrangler 4.122.0
  with patched transitive dependencies `sharp` 0.35.5, `undici` 7.30.1, and
  `ws` 8.23.0. Install them with `npm ci --ignore-scripts`.
- `.github/workflows/release.yml` installs Node 24.18.0 with a full-SHA-pinned
  `actions/setup-node` action before installing the release tooling.
- `scripts/generate-appcast.sh`, `scripts/setup-update-hosting.sh`,
  `scripts/publish-update.sh`, and `scripts/publish-release.sh` implement signed
  appcast generation, fail-closed R2 setup, atomic update publication, and
  GitHub release publication. `.github/workflows/release.yml` runs the release
  path for protected version tags or an existing-tag manual dispatch.

## Security Checks

- Secret-pattern scan found no AWS keys, OpenAI-style `sk-` keys, GitHub PATs,
  Slack tokens, or private key blocks outside ignored build/git directories.
- Keyword scan found expected release/documentation placeholders only. Public
  configuration includes `SPARKLE_PUBLIC_ED_KEY`,
  `DEVELOPER_ID_APPLICATION`, `NOTARYTOOL_KEYCHAIN_PROFILE`,
  `CLOUDFLARE_ACCOUNT_ID`, and `CLOUDFLARE_ZONE_ID`; secret placeholders
  include `CLOUDFLARE_API_TOKEN`, `R2_ACCESS_KEY_ID`, and
  `R2_SECRET_ACCESS_KEY`. No values are stored in the repository.
- `shellcheck`, `gitleaks`, and `trufflehog` were not installed in this local
  environment, so repository-local regex scans were used as the available
  fallback checks.
- Release credentials are read from environment variables. They are not stored
  in the repository.
- The release workflow uses bucket-scoped R2 S3 credentials for conditional
  object writes and does not receive the broader Cloudflare hosting-setup
  token. Mutable appcast updates require a newer numeric build version and an
  authoritative R2 ETag precondition.
- Local `.env`, private key, and certificate-like files are ignored by
  `.gitignore`.
- Permission recovery opens System Settings and requires the user to grant
  access manually. The app does not mutate TCC state or synthesize privacy
  approval input.
- Signed appcast generation and feed publication are automated. Live validation
  still requires user-controlled Apple, Sparkle, Cloudflare/R2, and GitHub
  credentials plus approval for external mutations; see `BLOCKERS.md`.

## Local Hygiene

- `.build/`, `.gstack/`, `.omo/`, `.swiftpm/`, `.worktrees/`, Xcode user state,
  DMGs, zips, app bundles, and `.debug-journal.md` are ignored local artifacts.
- Local worktrees and ignored evidence may exist during isolated verification;
  their presence is not repository release content.
- Unrelated user-owned changes in the primary checkout must remain untouched.
  Inspect status before staging, cleaning, or rewriting history instead of
  recording a temporary dirty/clean state in this document.

## Pull Request Version Policy

- After committing a release-relevant change, run
  `scripts/prepare-pr-version.sh origin/main HEAD patch` and commit the
  resulting `SwitchTab.xcodeproj/project.pbxproj` change.
- `release:minor` and `release:major` select the matching helper argument.
  Applying both labels fails the required `verify` check.
- Documentation-only changes (`*.md`, `*.markdown`, `docs/`, and `specs/`) and
  the exact landing contract paths `scripts/tests/landing-contract-test.sh`
  and `scripts/tests/agent-install-contract-test.sh` skip the version bump.
  Other scripts, workflows, and mixed app changes remain release-relevant.
- CI verifies the exact PR head with the helper from the current base commit.
  The check covers same-repository and fork PRs. Its token has read-only
  Contents permission, and its checkout drops credentials.
- Tagging runs after a release-relevant merge to protected `main`. It uses the
  App key from the `release` Environment and a short-lived Contents-write
  token scoped to `switchtab`.

Repository rollout requirements:

- labels `release:minor` and `release:major` must exist;
- `main` must require pull requests and the exact `verify` status check;
- required status checks must be strict so a branch behind `main` cannot merge.

If the base has advanced, update the branch from `main` and rerun version
preparation. Run it again if the release label changes. The helper derives
the marketing version and increments the build once from the base.
`scripts/plan-release.sh` verifies both increases again after merge.

## Standard Verification

Run these before treating release automation changes as complete:

```bash
for test_script in scripts/tests/*-test.sh; do
  bash "$test_script"
done
swift test
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project SwitchTab.xcodeproj -scheme SwitchTab \
  -configuration Debug -destination 'platform=macOS,arch=arm64' \
  CODE_SIGNING_ALLOWED=NO build
SPARKLE_PUBLIC_ED_KEY=dummy scripts/build-direct-distribution.sh --prepare-only
for script in scripts/*.sh scripts/tests/*.sh; do bash -n "$script"; done
ruby -e 'require "yaml"; YAML.safe_load(File.read(".github/workflows/release.yml"), aliases: true)'
npm ls --depth=0
git diff --check
```

Live focus, Cmd-Tab replacement, thumbnail, and permission-recovery scenarios
still require a real logged-in macOS session where the user grants the relevant
Accessibility and Screen Recording permissions.

## Last Verification

Recorded on 2026-07-21 without live external publication:

- All seven release contract tests passed: tooling, local wrapper, appcast
  generation, hosting setup, R2 update publication, GitHub release publication,
  and workflow contracts.
- `swift test`: passed; 18 tests, 0 failures.
- Unsigned `xcodebuild` Debug for `platform=macOS,arch=arm64` with
  `CODE_SIGNING_ALLOWED=NO`: passed.
- `SPARKLE_PUBLIC_ED_KEY=dummy scripts/build-direct-distribution.sh
  --prepare-only`: passed.
- Bash 3.2 syntax validation passed for all release and contract-test scripts.
- `.github/workflows/release.yml` parsed successfully as YAML.
- `npm ls` reported Wrangler 4.112.0 with transitive `sharp` 0.35.3, and
  `npm audit --audit-level=high` reported zero vulnerabilities.
- `git diff --check`: passed.
- User-specific path, Korean text, private-key block, and high-risk secret-literal
  scans found no release-content matches.
- No hosting setup, object upload, tag creation/push, or GitHub release mutation
  was performed during this verification.
