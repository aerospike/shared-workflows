#!/usr/bin/env bats

GIT_ROOT="$(git rev-parse --show-toplevel)"
SCRIPT="$GIT_ROOT/.github/workflows/deploy-artifacts/supersede-dev.sh"
HELD=test-generic-dev-local/my-app/1.2.3/app.tgz

# A redeploy of my-app 1.2.3 in project test. jf and curl are stubbed; JF_DATA holds the
# lifecycle records the curl stub serves.
setup() {
  export JF_CALLS="${BATS_TEST_TMPDIR}/jf-calls.log"
  export JF_DATA="${BATS_TEST_TMPDIR}/data"
  export GITHUB_STEP_SUMMARY="${BATS_TEST_TMPDIR}/summary.md"
  export RUNNER_TEMP="$BATS_TEST_TMPDIR"
  export GITHUB_TRIGGERING_ACTOR=octocat GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=aerospike/app \
    GITHUB_RUN_ID=42 GITHUB_RUN_ATTEMPT=2
  LOG="${BATS_TEST_TMPDIR}/deploy.log"
  : >"$JF_CALLS"
  : >"$GITHUB_STEP_SUMMARY"
  : >"$LOG"
  mkdir -p "$JF_DATA" "${BATS_TEST_TMPDIR}/bin"

  cat >"${BATS_TEST_TMPDIR}/bin/jf" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == "config" && $2 == "export" ]]; then
  printf '%s' '{"url":"https://jfrog.test/","accessToken":"tkn"}' | base64 | tr -d '\n'
  exit 0
fi
echo "jf $*" >>"$JF_CALLS"
[[ -z ${JF_FAILS-} || "jf $*" != *"$JF_FAILS"* ]] || exit 1
STUB
  cat >"${BATS_TEST_TMPDIR}/bin/curl" <<'STUB'
#!/usr/bin/env bash
cat >/dev/null
path="${*: -1}"
path="${path%%\?*}"
path="${path#https://jfrog.test/lifecycle/api/v2/promotion/records/my-app/}"
file="${JF_DATA}/records-${path//\//-}.json"
[[ -f $file ]] || exit 22
cat "$file"
STUB
  chmod +x "${BATS_TEST_TMPDIR}/bin/jf" "${BATS_TEST_TMPDIR}/bin/curl"
  export PATH="${BATS_TEST_TMPDIR}/bin:$PATH"
}

# refused PATH BUNDLE:VERSION: appends JFrog's refusal of an upload to the deploy log.
refused() {
  printf '      "message": "org.artifactory.exception.CancelException: The artifact %s is protected by Release Bundle v2 %s and cannot be deleted directly. Delete that promotion."\n' \
    "$1" "$2" >>"$LOG"
}

# promoted VERSION STAGE ID [PATH...]: records a completed promotion holding the paths.
promoted() {
  local version="$1" stage="$2" id="$3" records="${JF_DATA}/records-${1}.json"
  shift 3
  [[ -f $records ]] || jq -n '{promotions: [], total: 0}' >"$records"
  jq --arg s "$stage" --argjson id "$id" \
    '.promotions += [{environment: $s, status: "COMPLETED", created_millis: $id}] | .total = (.promotions | length)' \
    "$records" >"${records}.tmp"
  mv "${records}.tmp" "$records"
  jq -n '$ARGS.positional | {artifacts: map({path: .})}' --args "$@" >"${JF_DATA}/records-${version}-${id}.json"
}

supersede_dev() {
  run bash "$SCRIPT" --bundle-name my-app --version 1.2.3 --project test --log "$LOG" --build my-build/42-2 "$@"
}

record_file() {
  find "$BATS_TEST_TMPDIR" -maxdepth 1 -name '*-1.2.3-DEV.json'
}

@test "removes the earlier build named by the refusal from DEV, then stores the record and summary" {
  refused "$HELD" my-app:1.2.3
  refused "$HELD" my-app:1.2.3
  promoted 1.2.3 DEV 100 "$HELD" test-generic-dev-local/my-app/1.2.3/app.tgz.asc
  promoted 1.2.3 TEST 101 test-generic-test-local/my-app/1.2.3/app.tgz
  supersede_dev --reason $'CVE fix | rebuilt\nwith patch'
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$JF_CALLS")" = "jf release-bundle-delete-local my-app 1.2.3 DEV --project=test --quiet --sync" ]
  [[ $(sed -n 2p "$JF_CALLS") =~ ^jf\ rt\ upload\ .*-1\.2\.3-DEV\.json\ release-evidence-local/evidence/supersede/test/my-app/1\.2\.3/DEV/[0-9]{13}\.json\ --flat$ ]]
  [ "$(wc -l <"$JF_CALLS")" -eq 2 ]
  jq -e '.stage == "DEV" and .replaced == ["1.2.3"] and .replacedBy == "1.2.3" and .build == "my-build/42-2"
    and .actor == "octocat" and .reason == "CVE fix | rebuilt\nwith patch"
    and .run == "https://github.com/aerospike/app/actions/runs/42/attempts/2"' "$(record_file)"
  grep -Fxq '### Superseded at DEV' "$GITHUB_STEP_SUMMARY"
  grep -Fxq '| Reason | CVE fix \| rebuilt with patch |' "$GITHUB_STEP_SUMMARY"
}

@test "replaces an earlier revision of the version and defaults the reason" {
  refused "$HELD" my-app:1.2.3-41-1
  promoted 1.2.3-41-1 DEV 100 "$HELD"
  supersede_dev
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$JF_CALLS")" = "jf release-bundle-delete-local my-app 1.2.3-41-1 DEV --project=test --quiet --sync" ]
  jq -e '.replaced == ["1.2.3-41-1"] and .reason == "Rebuild of 1.2.3"' "$(record_file)"
}

@test "removes nothing when a refusal names another bundle or another version" {
  refused "$HELD" other-app:1.2.3
  promoted 1.2.3 DEV 100 "$HELD"
  supersede_dev
  [ "$status" -eq 1 ]
  [[ $output == *"is held by release bundle other-app, not my-app"* ]]

  : >"$LOG"
  refused "$HELD" my-app:1.2.30
  promoted 1.2.30 DEV 100 "$HELD"
  supersede_dev
  [ "$status" -eq 1 ]
  [[ $output == *"my-app/1.2.30, which is not an earlier build of 1.2.3"* ]]
  [ ! -s "$JF_CALLS" ]
}

@test "removes nothing when the earlier build is released" {
  for stage in PREVIEW INTERNAL PROD; do
    rm -f "${JF_DATA}"/records-*
    promoted 1.2.3 DEV 100 "$HELD"
    promoted 1.2.3 "$stage" 102 "prod-local/my-app/1.2.3/app.tgz"
    : >"$LOG"
    refused "$HELD" my-app:1.2.3
    supersede_dev
    [ "$status" -eq 1 ]
    [[ $output == *"my-app/1.2.3 is released (${stage}), so it cannot be replaced"* ]]
  done
  [ ! -s "$JF_CALLS" ]
}

@test "removes nothing unless a DEV promotion of the version lists the refused path" {
  refused "$HELD" my-app:1.2.3
  promoted 1.2.3 DEV 100 test-generic-dev-local/my-app/1.2.3/other.tgz
  promoted 1.2.3 TEST 101 "$HELD"
  supersede_dev
  [ "$status" -eq 1 ]
  [[ $output == *"but no DEV promotion of that version lists it"* ]]

  rm -f "${JF_DATA}"/records-*
  supersede_dev
  [ "$status" -eq 1 ]
  [[ $output == *"cannot read the promotion records for my-app/1.2.3"* ]]
  [ ! -s "$JF_CALLS" ]
}

@test "checks every refusal before removing any" {
  refused "$HELD" my-app:1.2.3
  refused test-generic-dev-local/shared/tool.sh other-app:9.0.0
  promoted 1.2.3 DEV 100 "$HELD"
  supersede_dev
  [ "$status" -eq 1 ]
  [ ! -s "$JF_CALLS" ]
}

@test "fails when the deploy failed for another reason" {
  echo '[Error] server response: 403 Forbidden' >"$LOG"
  supersede_dev
  [ "$status" -eq 1 ]
  [[ $output == *"not because a release bundle holds a path at DEV"* ]]
  [ ! -s "$JF_CALLS" ]
}

@test "fails without storing a record when the removal fails, and says so when the record cannot be stored" {
  refused "$HELD" my-app:1.2.3
  promoted 1.2.3 DEV 100 "$HELD"
  JF_FAILS="release-bundle-delete-local" supersede_dev
  [ "$status" -eq 1 ]
  [[ $output == *"could not remove my-app/1.2.3 from DEV"* ]]
  [ "$(wc -l <"$JF_CALLS")" -eq 1 ]

  : >"$JF_CALLS"
  JF_FAILS="rt upload" supersede_dev
  [ "$status" -eq 1 ]
  [[ $output == *"removed 1.2.3 from DEV but could not store the supersede record"* ]]
  grep -Fxq '| Replaced | 1.2.3 |' "$GITHUB_STEP_SUMMARY"
}
