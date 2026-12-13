#!/usr/bin/env bats

setup_file() {
    ACTION_DIR="$(cd "${BATS_TEST_DIRNAME}/../../../../actions/detect-artifacts" && pwd)"
    export ACTION_DIR
    export STEP_SCRIPT="${BATS_FILE_TMPDIR}/detect-step.sh"
    yq -r '.runs.steps[] | select(.id == "detect") | .run' "${ACTION_DIR}/action.yaml" >"$STEP_SCRIPT"
}

setup() {
    ((BASH_VERSINFO[0] >= 4)) || skip "detect_types.sh needs bash 4+"
    cd "$BATS_TEST_TMPDIR"
    mkdir -p build-artifacts
    export GITHUB_ACTION_PATH="$ACTION_DIR"
    export GITHUB_OUTPUT="${BATS_TEST_TMPDIR}/github-output"
    export ARTIFACTS_DIR=build-artifacts
    export WORKING_DIR=""
    : >"$GITHUB_OUTPUT"
}

run_step() {
    SCRIPT_PATH="$1" run bash "$STEP_SCRIPT"
}

@test "an empty script-path runs detect_types.sh from the action's repository" {
    cat >build-artifacts/release-bundle-record.json <<'EOF'
{"artifacts":[{"package_type":"docker","package_name":"aerospike-server","package_version":"8.1.0.0","source_repository_key":"database-docker-dev-local"}]}
EOF
    run_step ""
    [ "$status" -eq 0 ]
    [ "$(cat structured_build_artifacts/generic/docker/docker-images.json)" = '{"package_name":"aerospike-server","package_version":"8.1.0.0","source_repository_key":"database-docker-dev-local"}' ]
    grep -qx 'structured-artifacts-dir=structured_build_artifacts' "$GITHUB_OUTPUT"
}

@test "script-path runs the given script" {
    cat >stub.sh <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >stub.log
EOF
    run_step "$PWD/stub.sh"
    [ "$status" -eq 0 ]
    [ "$(cat stub.log)" = "--artifacts-dir build-artifacts" ]
}

@test "a script-path that does not exist fails" {
    run_step "missing/detect_types.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"detect_types script not found at missing/detect_types.sh"* ]]
}
