#!/usr/bin/env bats

WORKFLOWS_DIR="${BATS_TEST_DIRNAME}/../.."
VERIFY_STEP="Verify shared-workflows commit"
SELF_CHECKOUT='select((.uses // "") | test("^actions/checkout@"))
    | select(.with.repository == "aerospike/shared-workflows" or .with.repository == "${{ job.workflow_repository }}")'

# Prints "<workflow file>\t<job>" for every job that checks out shared-workflows.
self_checkout_jobs() {
    local wf
    for wf in "$WORKFLOWS_DIR"/reusable_*.yaml; do
        yq -r ".jobs | to_entries[] | select([(.value.steps // [])[] | ${SELF_CHECKOUT}] | length > 0) | .key" "$wf" |
            sed "s|^|$(basename "$wf")$(printf '\t')|"
    done
}

@test "shared-workflows is checked out at the running workflow's repository and commit" {
    local wf repository ref found=0
    for wf in "$WORKFLOWS_DIR"/reusable_*.yaml; do
        while IFS=$'\t' read -r repository ref; do
            found=$((found + 1))
            [ "$repository" = '${{ job.workflow_repository }}' ] || { echo "$(basename "$wf"): repository: $repository"; return 1; }
            [ "$ref" = '${{ job.workflow_sha }}' ] || { echo "$(basename "$wf"): ref: $ref"; return 1; }
        done < <(yq -r ".jobs[] | select(has(\"steps\")) | .steps[] | ${SELF_CHECKOUT} | .with.repository + \"\\t\" + .with.ref" "$wf")
    done
    [ "$found" -gt 0 ]
}

@test "the verify step fails without the running commit and warns when gh-workflows-ref is set" {
    local wf job script sha repository ref want_status want_output found=0
    script="${BATS_TEST_TMPDIR}/verify.sh"
    while IFS=$'\t' read -r wf job; do
        found=$((found + 1))
        yq -r ".jobs[\"${job}\"].steps[] | select(.name == \"${VERIFY_STEP}\") | .run" "$WORKFLOWS_DIR/$wf" >"$script"
        while IFS='|' read -r sha repository ref want_status want_output; do
            WORKFLOW_SHA="$sha" WORKFLOW_REPOSITORY="$repository" GH_WORKFLOWS_REF="$ref" run bash "$script"
            # shellcheck disable=SC2053
            [[ $status -eq $want_status && $output == $want_output ]] ||
                { echo "${wf} ${job} [${sha}|${repository}|${ref}]: status ${status}: ${output}"; return 1; }
        done <<'CASES'
|aerospike/shared-workflows||1|::error::*
0123abc|||1|::error::*
0123abc|aerospike/shared-workflows|v5.0.0|0|::warning::*aerospike/shared-workflows@0123abc*
0123abc|aerospike/shared-workflows||0|
CASES
    done < <(self_checkout_jobs)
    [ "$found" -gt 0 ]
}
