#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
WORKFLOW_PATH="$PROJECT_ROOT/.github/workflows/ci.yml"

[[ -f "$WORKFLOW_PATH" ]] || {
    echo 'FAIL: missing .github/workflows/ci.yml' >&2
    exit 1
}

/usr/bin/ruby - "$WORKFLOW_PATH" <<'RUBY'
require "yaml"

path = ARGV.fetch(0)
source = File.read(path)
workflow = YAML.safe_load(source, permitted_classes: [], permitted_symbols: [], aliases: false)

CHECKOUT_ACTION = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"
SETUP_NODE_ACTION = "actions/setup-node@820762786026740c76f36085b0efc47a31fe5020"

def assert(condition, message)
  raise "FAIL: #{message}" unless condition
end

def steps_by_name(job)
  steps = job.fetch("steps")
  grouped = steps.group_by { |step| step["name"] }
  assert(grouped.values.all? { |entries| entries.length == 1 }, "step names must be unique")
  grouped.transform_values(&:first)
end

assert(workflow["name"] == "CI", "workflow name must remain CI")
assert(workflow.fetch("on") == {
  "pull_request" => { "types" => %w[opened reopened synchronize labeled unlabeled] },
}, "pull_request activity types must be exact")
assert(workflow["permissions"] == { "contents" => "read" }, "workflow permissions must default to contents: read")
assert(workflow["concurrency"] == {
  "group" => "switchtab-ci-${{ github.event.pull_request.number }}",
  "cancel-in-progress" => true,
}, "CI concurrency must serialize each pull request")
assert(workflow.fetch("jobs").keys == ["verify"], "verify must be the only PR job")

ci_job = workflow.fetch("jobs").fetch("verify")
assert(ci_job["runs-on"] == "macos-26", "CI must run on macos-26")
assert(ci_job["permissions"] == { "contents" => "read" }, "CI job permissions must be exactly contents: read")
assert(ci_job["timeout-minutes"].is_a?(Integer) && ci_job["timeout-minutes"].between?(1, 45), "CI timeout must be bounded")

ci_names = ci_job.fetch("steps").map { |step| step["name"] }
assert(ci_names == [
  "Checkout pull request head",
  "Check pull request version",
  "Validate release plan",
  "Setup Node.js",
  "Install release tooling",
  "Run release contract tests",
  "Run Swift tests",
  "Build unsigned Debug app"
], "CI semantic step list must be exact")
ci_steps = steps_by_name(ci_job)

ci_checkout = ci_steps.fetch("Checkout pull request head")
assert(ci_checkout["uses"] == CHECKOUT_ACTION, "CI checkout must use the existing reviewed SHA")
assert(ci_checkout["with"] == {
  "ref" => "${{ github.event.pull_request.head.sha }}",
  "fetch-depth" => 0,
  "persist-credentials" => false
}, "CI checkout must use the exact PR head with full history and no retained credentials")

ci_plan = ci_steps.fetch("Validate release plan")
assert(ci_plan["id"] == "release-plan", "CI planner must expose release-plan outputs")
assert(ci_plan["shell"] == "bash", "CI planner must explicitly use bash")
assert(ci_plan["env"] == {
  "BASE_SHA" => "${{ github.event.pull_request.base.sha }}",
  "HEAD_SHA" => "${{ github.event.pull_request.head.sha }}"
}, "CI planner must receive exact PR base and head SHAs")
assert(ci_plan["run"] == 'scripts/plan-release.sh "$BASE_SHA" "$HEAD_SHA" "$GITHUB_OUTPUT"', "CI planner must write directly to GITHUB_OUTPUT")

ci_node = ci_steps.fetch("Setup Node.js")
assert(ci_node["uses"] == SETUP_NODE_ACTION, "CI setup-node must use the existing reviewed SHA")
assert(ci_node["with"] == { "node-version" => "24.18.0" }, "CI Node.js version must match release verification")

ci_install = ci_steps.fetch("Install release tooling")
assert(ci_install["shell"] == "bash", "CI tooling install must explicitly use bash")
assert(ci_install["run"] == "npm ci --ignore-scripts", "CI tooling install command must be exact")

expected_contract_tests = %w[
  scripts/tests/release-tooling-test.sh
  scripts/tests/release-local-test.sh
  scripts/tests/release-secrets-test.sh
  scripts/tests/generate-appcast-test.sh
  scripts/tests/generate-release-manifest-test.sh
  scripts/tests/setup-update-hosting-test.sh
  scripts/tests/publish-update-test.sh
  scripts/tests/publish-release-test.sh
  scripts/tests/dispatch-homebrew-update-test.sh
  scripts/tests/release-workflow-test.sh
  scripts/tests/plan-release-test.sh
  scripts/tests/prepare-pr-version-test.sh
  scripts/tests/ci-workflow-test.sh
  scripts/tests/automatic-release-workflow-test.sh
]
ci_contracts = ci_steps.fetch("Run release contract tests")
assert(ci_contracts["shell"] == "bash", "CI contract tests must explicitly use bash")
contract_source = ci_contracts.fetch("run")
assert(contract_source.include?("set -euo pipefail"), "CI contract loop must fail closed")
assert(contract_source.scan(%r{scripts/tests/[a-z0-9-]+-test\.sh}) == expected_contract_tests, "CI must run the exact release contract suite")
assert(contract_source.include?('bash "$test_script"'), "CI must execute every listed contract test with bash")

swift_test = ci_steps.fetch("Run Swift tests")
assert(swift_test == { "name" => "Run Swift tests", "shell" => "bash", "run" => "swift test" }, "CI Swift test command must be exact")

build = ci_steps.fetch("Build unsigned Debug app")
assert(build["shell"] == "bash", "CI build must explicitly use bash")
build_source = build.fetch("run")
assert(build_source.include?("set -euo pipefail"), "CI build must fail closed")
assert(build_source.include?("xcodebuild"), "CI build must invoke xcodebuild")
assert(build_source.include?("-project SwitchTab.xcodeproj"), "CI build must use SwitchTab.xcodeproj")
assert(build_source.include?("-scheme SwitchTab"), "CI build must use the SwitchTab scheme")
assert(build_source.include?("-configuration Debug"), "CI build must use Debug configuration")
assert(build_source.include?("-destination 'platform=macOS,arch=arm64'"), "CI build must target macOS arm64")
assert(build_source.include?("CODE_SIGNING_ALLOWED=NO"), "CI build must disable code signing")

actions = workflow.fetch("jobs").values.flat_map { |job| job.fetch("steps") }
  .map { |step| step["uses"] }.compact
assert(actions == [CHECKOUT_ACTION, SETUP_NODE_ACTION], "CI must only use pinned checkout and setup-node")
assert(!source.match?(/\bsecrets\s*[.\[]|toJSON\(secrets\)|git push|create-github-app-token/), "CI must never read secrets or push commits")
assert(!ci_job.key?("if") && !ci_job.key?("needs"), "the required verify check must run on every PR")
assert(!ci_job.key?("environment"), "PR code must never receive an Environment")
check = ci_steps.fetch("Check pull request version")
assert(check.fetch("env") == {
  "BASE_REF" => "${{ github.event.pull_request.base.ref }}",
  "BASE_SHA" => "${{ github.event.pull_request.base.sha }}",
  "HEAD_SHA" => "${{ github.event.pull_request.head.sha }}",
  "LABELS_JSON" => "${{ toJSON(github.event.pull_request.labels.*.name) }}",
}, "version check must use the event SHAs and labels")
RUBY

# Run the workflow step on local commits, with a changed head copy of the helper.
temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT
export RUNNER_TEMP="$temp_dir"
check="$temp_dir/ci-version-check.sh"
/usr/bin/ruby -ryaml -e 'puts YAML.safe_load(File.read(ARGV[0])).fetch("jobs").fetch("verify").fetch("steps").find { |s| s["name"] == "Check pull request version" }.fetch("run")' "$WORKFLOW_PATH" > "$check"
mkdir "$temp_dir/repo"
cd "$temp_dir/repo"
git init -q
git config user.name 'SwitchTab Test'
git config user.email 'switchtab@example.invalid'
mkdir -p scripts SwitchTab.xcodeproj
cp "$PROJECT_ROOT/scripts/prepare-pr-version.sh" scripts/
project=SwitchTab.xcodeproj/project.pbxproj
printf 'MARKETING_VERSION = 1.2.3;\nCURRENT_PROJECT_VERSION = 7;\n' > "$project"
git add .
git commit -qm base
export BASE_REF=main BASE_SHA HEAD_SHA LABELS_JSON
BASE_SHA="$(git rev-parse HEAD)"
LABELS_JSON='[]'

touch README.md
git add README.md
git commit -qm docs
HEAD_SHA="$(git rev-parse HEAD)"
bash "$check"

printf 'exit 37\n' > scripts/prepare-pr-version.sh
git add scripts/prepare-pr-version.sh
git commit -qm product
HEAD_SHA="$(git rev-parse HEAD)"
if bash "$check" > "$temp_dir/output" 2>&1; then
    echo 'FAIL: required verify check accepted a missing version bump' >&2
    exit 1
fi
grep -Fq 'commit the updated Xcode project' "$temp_dir/output"
grep -Fxq 'MARKETING_VERSION = 1.2.4;' "$project"
git add "$project"
git commit -qm patch
HEAD_SHA="$(git rev-parse HEAD)"
bash "$check"

LABELS_JSON='["release:minor"]'
if bash "$check" > "$temp_dir/output" 2>&1; then
    echo 'FAIL: required verify check accepted a patch for a minor label' >&2
    exit 1
fi
grep -Fxq 'MARKETING_VERSION = 1.3.0;' "$project"
git add "$project"
git commit -qm minor
HEAD_SHA="$(git rev-parse HEAD)"
bash "$check"
LABELS_JSON='["release:minor", "release:major"]'
if bash "$check" > "$temp_dir/output" 2>&1; then
    echo 'FAIL: required verify check accepted conflicting labels' >&2
    exit 1
fi
grep -Fq 'Conflicting release labels' "$temp_dir/output"

echo 'ci-workflow-test: PASS'
