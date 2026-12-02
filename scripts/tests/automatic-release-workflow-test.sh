#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
AUTOMATIC_WORKFLOW_PATH="$PROJECT_ROOT/.github/workflows/automatic-release.yml"

fail() {
    echo "FAIL: $1" >&2
    exit 1
}

missing_workflows=()
[[ -f "$AUTOMATIC_WORKFLOW_PATH" ]] || missing_workflows+=(".github/workflows/automatic-release.yml")
[[ "${#missing_workflows[@]}" -eq 0 ]] || fail "missing workflows: ${missing_workflows[*]}"

/usr/bin/ruby - "$AUTOMATIC_WORKFLOW_PATH" <<'RUBY'
require "yaml"

automatic_source = File.read(ARGV.fetch(0))
automatic = YAML.safe_load(automatic_source, permitted_classes: [], permitted_symbols: [], aliases: false)

CHECKOUT_ACTION = "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1"
APP_TOKEN_ACTION = "actions/create-github-app-token@67018539274d69449ef7c02e8e71183d1719ab42"
RELEASE_CONDITION = "${{ needs.plan.outputs.release == 'true' }}"
RECOVERY_CONDITION = "${{ steps.tag.outputs.created == 'false' }}"

def assert(condition, message)
  raise "FAIL: #{message}" unless condition
end

def steps_by_name(job, label)
  steps = job.fetch("steps")
  grouped = steps.group_by { |step| step["name"] }
  duplicates = grouped.select { |_name, entries| entries.length != 1 }.keys
  assert(duplicates.empty?, "#{label} step names must be unique: #{duplicates.join(', ')}")
  grouped.transform_values(&:first)
end

def assert_sha_pinned_actions(workflow, expected, label)
  actions = workflow.fetch("jobs").values.flat_map { |job| job.fetch("steps") }
    .map { |step| step["uses"] }.compact
  assert(actions == expected, "#{label} action list must be exact")
  actions.each do |action|
    assert(action.match?(%r{\A[^@]+@[0-9a-f]{40}\z}), "#{label} actions must use reviewed full SHAs")
  end
end

def assert_no_release_secrets(source, label, allowed: [])
  unexpected = source.scan(/secrets\.([A-Z0-9_]+)/).flatten - allowed
  assert(unexpected.empty?, "#{label} contains unexpected repository secrets: #{unexpected.join(', ')}")
  forbidden = %w[
    APPLE_CERTIFICATE_P12_BASE64
    APPLE_CERTIFICATE_PASSWORD
    APPLE_NOTARY_KEY_P8_BASE64
    APPLE_NOTARY_KEY_ID
    APPLE_NOTARY_ISSUER_ID
    SPARKLE_PRIVATE_ED_KEY
    R2_ACCESS_KEY_ID
    R2_SECRET_ACCESS_KEY
    TAP_GITHUB_APP_PRIVATE_KEY
  ]
  referenced = (forbidden - allowed).select { |name| source.include?(name) }
  assert(referenced.empty?, "#{label} contains release credential names: #{referenced.join(', ')}")
end

assert(automatic["name"] == "Automatic Release", "main workflow name must be Automatic Release")
assert(automatic.fetch("on") == { "push" => { "branches" => ["main"] } }, "automatic release must run only for pushes to main")
expected_permissions = { "contents" => "read", "actions" => "write" }
assert(automatic["permissions"] == { "contents" => "read" }, "automatic release GITHUB_TOKEN must be read-only for contents")
assert(automatic["concurrency"] == {
  "group" => "switchtab-automatic-release",
  "cancel-in-progress" => false,
  "queue" => "max"
}, "automatic release must use a fixed serialized, non-cancelling max queue")
assert(automatic.fetch("jobs").keys == %w[plan release], "automatic release must plan before accessing its Environment")

plan_job = automatic.fetch("jobs").fetch("plan")
assert(!plan_job.key?("environment") && !plan_job.key?("permissions"), "planning must inherit the read-only token without an Environment")
assert(plan_job.fetch("outputs") == { "release" => "${{ steps.release-plan.outputs.release }}", "tag" => "${{ steps.release-plan.outputs.tag }}" }, "planning must expose only release and tag")
automatic_job = automatic.fetch("jobs").fetch("release")
assert(automatic_job["needs"] == "plan" && automatic_job["if"] == RELEASE_CONDITION, "only a release-relevant protected main commit may tag")
assert(automatic_job["environment"] == "release", "the tagger must use the protected release Environment")
assert(automatic_job["runs-on"] == "ubuntu-latest", "automatic release must use ubuntu-latest")
assert(automatic_job["permissions"] == expected_permissions, "automatic release job permissions must be exact")
assert(automatic_job["timeout-minutes"].is_a?(Integer) && automatic_job["timeout-minutes"].between?(1, 15), "automatic release timeout must be bounded")

plan_steps = steps_by_name(plan_job, "release planning")
assert(plan_steps.keys == ["Checkout pushed commit", "Verify pushed commit", "Plan release"], "planning must remain isolated")
automatic_names = automatic_job.fetch("steps").map { |step| step["name"] }
assert(automatic_names == [
  "Create tagging GitHub App token",
  "Checkout for tag publication",
  "Fetch tags",
  "Create or verify annotated release tag",
  "Dispatch release workflow"
], "automatic release semantic step list must be exact")
automatic_steps = steps_by_name(automatic_job, "automatic release")

automatic_checkout = plan_steps.fetch("Checkout pushed commit")
assert(automatic_checkout["uses"] == CHECKOUT_ACTION, "automatic release checkout must use the existing reviewed SHA")
assert(automatic_checkout["with"] == {
  "ref" => "${{ github.sha }}",
  "fetch-depth" => 0,
  "persist-credentials" => false,
  "token" => "${{ github.token }}"
}, "release planning must not retain GITHUB_TOKEN credentials")

tag_token = automatic_steps.fetch("Create tagging GitHub App token")
assert(tag_token["id"] == "tag-token" && tag_token["uses"] == APP_TOKEN_ACTION, "tagging must use the pinned App token action")
assert(tag_token["with"] == {
  "app-id" => "${{ vars.TAP_GITHUB_APP_ID }}",
  "private-key" => "${{ secrets.TAP_GITHUB_APP_PRIVATE_KEY }}",
  "owner" => "sonim1",
  "repositories" => "switchtab",
  "permission-contents" => "write"
}, "tagging token must be scoped to switchtab Contents write")
tag_checkout = automatic_steps.fetch("Checkout for tag publication")
assert(tag_checkout["uses"] == CHECKOUT_ACTION && tag_checkout["with"] == {
  "ref" => "${{ github.sha }}",
  "fetch-depth" => 0,
  "persist-credentials" => true,
  "token" => "${{ steps.tag-token.outputs.token }}"
}, "tag publication must use the App token at the exact verified commit")

verify = plan_steps.fetch("Verify pushed commit")
assert(verify["shell"] == "bash", "pushed-commit verification must explicitly use bash")
assert(verify["env"] == { "EXPECTED_SHA" => "${{ github.sha }}" }, "pushed-commit verification must receive github.sha")
verify_source = verify.fetch("run")
assert(verify_source.include?('head_commit="$(git rev-parse HEAD)"'), "pushed-commit verification must resolve HEAD")
assert(verify_source.include?('[[ "$head_commit" != "$EXPECTED_SHA" ]]'), "pushed-commit verification must fail closed on mismatch")

automatic_plan = plan_steps.fetch("Plan release")
assert(automatic_plan["id"] == "release-plan", "automatic planner must expose release-plan outputs")
assert(automatic_plan["shell"] == "bash", "automatic planner must explicitly use bash")
assert(automatic_plan["env"] == {
  "BASE_SHA" => "${{ github.event.before }}",
  "HEAD_SHA" => "${{ github.sha }}"
}, "automatic planner must receive the push before and head SHAs")
assert(automatic_plan["run"] == 'scripts/plan-release.sh "$BASE_SHA" "$HEAD_SHA" "$GITHUB_OUTPUT"', "automatic planner must write directly to GITHUB_OUTPUT")

%w[Create\ tagging\ GitHub\ App\ token Checkout\ for\ tag\ publication Fetch\ tags Create\ or\ verify\ annotated\ release\ tag].each do |step_name|
  step = automatic_steps.fetch(step_name)
  assert(!step.key?("if"), "#{step_name} must always run inside the gated release job")
  assert(!step.key?("continue-on-error"), "#{step_name} must fail the job on error")
end

fetch_tags = automatic_steps.fetch("Fetch tags")
assert(fetch_tags["shell"] == "bash", "tag fetch must explicitly use bash")
assert(fetch_tags["run"] == "git fetch --force --tags origin", "automatic release must fetch tags before validation")

tag_step = automatic_steps.fetch("Create or verify annotated release tag")
assert(tag_step["id"] == "tag", "tag step must expose whether it created a new tag")
assert(tag_step["shell"] == "bash", "tag step must explicitly use bash")
assert(tag_step["env"] == {
  "RELEASE_TAG" => "${{ needs.plan.outputs.tag }}",
  "EXPECTED_SHA" => "${{ github.sha }}"
}, "tag step must use only the planned tag and exact pushed SHA")
tag_source = tag_step.fetch("run")
assert(tag_source.include?("set -euo pipefail"), "tag handling must fail closed")
assert(tag_source.include?('tag_ref="refs/tags/$RELEASE_TAG"'), "tag handling must use an exact tag ref")
assert(tag_source.include?('git show-ref --verify --quiet "$tag_ref"'), "existing tag detection must use the exact ref")
assert(tag_source.include?('tag_object_type="$(git cat-file -t "$tag_ref")"'), "existing tag validation must inspect the Git object type")
assert(tag_source.include?('[[ "$tag_object_type" != \'tag\' ]]'), "existing lightweight tags must be rejected")
assert(tag_source.include?('tag_commit="$(git rev-parse "$tag_ref^{commit}")"'), "existing annotated tags must be peeled to a commit")
assert(tag_source.include?('[[ "$tag_commit" != "$EXPECTED_SHA" ]]'), "existing tags on another commit must be rejected")
assert(tag_source.include?("git config user.name 'github-actions[bot]'"), "tagger name must be fixed")
assert(tag_source.include?("git config user.email '41898282+github-actions[bot]@users.noreply.github.com'"), "tagger email must be fixed")
assert(tag_source.include?('git tag --annotate "$RELEASE_TAG" "$EXPECTED_SHA" --message "Release $RELEASE_TAG"'), "new tags must be annotated on the exact pushed SHA")
push_lines = tag_source.lines.map(&:strip).select { |line| line.start_with?("git push ") }
assert(push_lines == ['git push origin "$tag_ref:$tag_ref"'], "tag publication must push only the exact tag ref without force")

dispatch = automatic_steps.fetch("Dispatch release workflow")
assert(dispatch["if"] == RECOVERY_CONDITION, "dispatch must recover existing tags without duplicating App-token push releases")
assert(!dispatch.key?("continue-on-error"), "recovery dispatch must fail on error")
assert(dispatch["shell"] == "bash", "release dispatch must explicitly use bash")
assert(dispatch["env"] == {
  "GH_TOKEN" => "${{ github.token }}",
  "RELEASE_TAG" => "${{ needs.plan.outputs.tag }}"
}, "release dispatch must use only github.token and the planned tag")
assert(dispatch["run"] == 'gh workflow run release.yml --ref "$RELEASE_TAG" -f tag="$RELEASE_TAG"', "release workflow and source must both resolve through the planned tag")

assert_sha_pinned_actions(automatic, [CHECKOUT_ACTION, APP_TOKEN_ACTION, CHECKOUT_ACTION], "automatic release")
assert_no_release_secrets(automatic_source, "automatic release", allowed: ["TAP_GITHUB_APP_PRIVATE_KEY"])
assert(!automatic_source.include?("refs/heads/main:refs/tags"), "automatic release must not turn the main branch into a tag ref")
RUBY

TEMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/switchtab-automatic-release-workflow.XXXXXX")"
trap 'rm -rf "$TEMP_ROOT"' EXIT
TAG_HARNESS="$TEMP_ROOT/tag-step.sh"
DISPATCH_HARNESS="$TEMP_ROOT/dispatch-step.sh"

/usr/bin/ruby - "$AUTOMATIC_WORKFLOW_PATH" > "$TAG_HARNESS" <<'RUBY'
require "yaml"

workflow = YAML.safe_load(File.read(ARGV.fetch(0)), permitted_classes: [], permitted_symbols: [], aliases: false)
step = workflow.fetch("jobs").fetch("release").fetch("steps")
  .find { |entry| entry["name"] == "Create or verify annotated release tag" }
raise "missing tag step" unless step

puts "#!/usr/bin/env bash"
puts step.fetch("run")
RUBY
chmod +x "$TAG_HARNESS"

/usr/bin/ruby - "$AUTOMATIC_WORKFLOW_PATH" > "$DISPATCH_HARNESS" <<'RUBY'
require "yaml"
workflow = YAML.safe_load(File.read(ARGV.fetch(0)), permitted_classes: [], permitted_symbols: [], aliases: false)
step = workflow.fetch("jobs").fetch("release").fetch("steps")
  .find { |entry| entry["name"] == "Dispatch release workflow" }
raise "missing dispatch step" unless step
puts step.fetch("run")
RUBY

REMOTE_REPOSITORY="$TEMP_ROOT/remote.git"
TAG_REPOSITORY="$TEMP_ROOT/repository"
git init --quiet --bare "$REMOTE_REPOSITORY"
git init --quiet "$TAG_REPOSITORY"
(
    cd -- "$TAG_REPOSITORY"
    git config user.name 'SwitchTab Test'
    git config user.email 'switchtab@example.invalid'
    mkdir -p .github/workflows
    printf 'name: tagged release workflow\n' > .github/workflows/release.yml
    git add .github/workflows/release.yml
    git commit --quiet -m 'release target'
    git branch -M main
    git remote add origin "$REMOTE_REPOSITORY"
    git push --quiet --set-upstream origin main
)
EXPECTED_COMMIT="$(git -C "$TAG_REPOSITORY" rev-parse HEAD)"
export GITHUB_OUTPUT="$TEMP_ROOT/tag-output"

# A missing target is created as an annotated tag on the exact commit and only that ref is pushed.
(
    cd -- "$TAG_REPOSITORY"
    RELEASE_TAG='v1.0.1' EXPECTED_SHA="$EXPECTED_COMMIT" /bin/bash "$TAG_HARNESS"
)
[[ "$(git --git-dir="$REMOTE_REPOSITORY" cat-file -t refs/tags/v1.0.1)" == 'tag' ]] || \
    fail 'new release tag was not annotated'
[[ "$(git --git-dir="$REMOTE_REPOSITORY" rev-parse 'refs/tags/v1.0.1^{commit}')" == "$EXPECTED_COMMIT" ]] || \
    fail 'new release tag did not resolve to the exact pushed commit'
[[ "$(cat "$GITHUB_OUTPUT")" == 'created=true' ]] || fail 'new tag must suppress an additional recovery dispatch'

# A rerun accepts the same annotated tag without replacing its tag object.
ORIGINAL_TAG_OBJECT="$(git -C "$TAG_REPOSITORY" rev-parse refs/tags/v1.0.1)"
: > "$GITHUB_OUTPUT"
(
    cd -- "$TAG_REPOSITORY"
    RELEASE_TAG='v1.0.1' EXPECTED_SHA="$EXPECTED_COMMIT" /bin/bash "$TAG_HARNESS"
)
[[ "$(git -C "$TAG_REPOSITORY" rev-parse refs/tags/v1.0.1)" == "$ORIGINAL_TAG_OBJECT" ]] || \
    fail 'rerun replaced an existing annotated tag'
[[ "$(cat "$GITHUB_OUTPUT")" == 'created=false' ]] || fail 'existing tag must allow an explicit recovery dispatch'

# A lightweight tag must fail closed even when it resolves to the expected commit.
git -C "$TAG_REPOSITORY" tag v1.0.1-lightweight "$EXPECTED_COMMIT"
set +e
output="$(cd -- "$TAG_REPOSITORY" && RELEASE_TAG='v1.0.1-lightweight' EXPECTED_SHA="$EXPECTED_COMMIT" /bin/bash "$TAG_HARNESS" 2>&1)"
status=$?
set -e
[[ "$status" -ne 0 ]] || fail 'lightweight release tag was accepted'
[[ "$output" == *'not an annotated tag'* ]] || fail "lightweight tag failure was not explicit: $output"

# An annotated tag that peels to another commit must fail closed.
(
    cd -- "$TAG_REPOSITORY"
    git commit --allow-empty --quiet -m 'conflicting target'
    git tag --annotate v1.0.1-conflict HEAD --message 'conflicting tag'
)
set +e
output="$(cd -- "$TAG_REPOSITORY" && RELEASE_TAG='v1.0.1-conflict' EXPECTED_SHA="$EXPECTED_COMMIT" /bin/bash "$TAG_HARNESS" 2>&1)"
status=$?
set -e
[[ "$status" -ne 0 ]] || fail 'conflicting annotated release tag was accepted'
[[ "$output" == *'does not match the pushed commit'* ]] || fail "conflicting tag failure was not explicit: $output"

# Advancing main after tag creation must not change the workflow selected by dispatch.
(
    cd -- "$TAG_REPOSITORY"
    printf 'name: newer main workflow\n' > .github/workflows/release.yml
    git add .github/workflows/release.yml
    git commit --quiet -m 'advance main workflow'
    git push --quiet origin main
)
mkdir -p "$TEMP_ROOT/bin"
cat > "$TEMP_ROOT/bin/gh" <<'BASH'
#!/usr/bin/env bash
set -euo pipefail
[[ "$#" -eq 7 && "$1" == workflow && "$2" == run && "$3" == release.yml && "$4" == --ref && "$6" == -f ]]
printf '%s\n' "$5" "$7" > "$DISPATCH_RECORD"
git show "$5:.github/workflows/release.yml" > "$DISPATCH_WORKFLOW_RECORD"
BASH
chmod +x "$TEMP_ROOT/bin/gh"
(
    cd -- "$TAG_REPOSITORY"
    PATH="$TEMP_ROOT/bin:/usr/bin:/bin" RELEASE_TAG='v1.0.1' \
        DISPATCH_RECORD="$TEMP_ROOT/dispatch-record" \
        DISPATCH_WORKFLOW_RECORD="$TEMP_ROOT/dispatch-workflow" \
        /bin/bash "$DISPATCH_HARNESS"
)
[[ "$(sed -n '1p' "$TEMP_ROOT/dispatch-record")" == 'v1.0.1' ]] || fail 'dispatch selected moving main instead of the release tag'
[[ "$(sed -n '2p' "$TEMP_ROOT/dispatch-record")" == 'tag=v1.0.1' ]] || fail 'dispatch tag input did not match its workflow ref'
[[ "$(cat "$TEMP_ROOT/dispatch-workflow")" == 'name: tagged release workflow' ]] || fail 'main advance changed the dispatched workflow source'

bash -n "$0"
echo 'automatic release workflow contract tests passed'
