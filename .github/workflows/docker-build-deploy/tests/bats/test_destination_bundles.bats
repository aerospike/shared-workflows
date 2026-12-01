#!/usr/bin/env bats
#
# Quay and OpenShift test bundles. The list is the plan the dispatch workflow
# builds. A version that already exists stops the run.

SCRIPT="${BATS_TEST_DIRNAME}/../../create-test-destination-bundles.sh"

SEARCH_CMD="release-bundle-search versions test-docker-release --project=test --format=json"

setup() {
    export JF_LOG="${BATS_TEST_TMPDIR}/jf.log"
    export JF_RESPONSE="${BATS_TEST_TMPDIR}/response.json"
    : >"$JF_LOG"
    mkdir -p "${BATS_TEST_TMPDIR}/bin"
    cat >"${BATS_TEST_TMPDIR}/bin/jf" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$JF_LOG"
if [[ ${1-} == release-bundle-search ]]; then
    cat "$JF_RESPONSE"
fi
EOF
    chmod +x "${BATS_TEST_TMPDIR}/bin/jf"
    export PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

@test "dry run prints the bundle list and does not call jf" {
    run bash "$SCRIPT" --dry-run
    [ "$status" -eq 0 ]
    [ ! -s "$JF_LOG" ]

    local version image count destination expected=""
    while IFS=$'\t' read -r version image count destination; do
        expected+="${version} ${image} ${count} ${destination}"$'\n'
    done <<'EOF'
quay-1	test-image	1	quay
openshift-1	test-image	1	openshift
quay-openshift-1	test-image	1	quay,openshift
openshift-2	test-image	2	openshift
EOF
    [ "$output" = "${expected%$'\n'}" ]
}

@test "an existing version stops the run and other versions stay" {
    local versions status_want version
    while IFS=$'\t' read -r versions status_want; do
        if [[ $versions == NONE ]]; then
            versions=""
        fi
        if [[ $versions == INVALID ]]; then
            printf '%s\n' 'not-json' >"$JF_RESPONSE"
        else
            jq -n --arg versions "$versions" '
                {
                    release_bundles: (
                        if $versions == "" then []
                        else ($versions | split(",") | map({
                            release_bundle_name: "test-docker-release",
                            release_bundle_version: .
                        }))
                        end
                    )
                }
            ' >"$JF_RESPONSE"
        fi
        : >"$JF_LOG"
        run bash "$SCRIPT"
        [ "$status" -eq "$status_want" ]
        [ "$(cat "$JF_LOG")" = "$SEARCH_CMD" ]
        [[ $output != *7.8.12* ]]
        [[ $output != *[Dd]elet* ]]
        if [[ $status_want -eq 0 ]]; then
            [ "$output" = "No test-docker-release version from this list exists in test-release-bundles-v2." ]
        elif [[ $versions == INVALID ]]; then
            [[ $output == *"unexpected release bundle search response for test-docker-release"* ]]
        else
            while IFS= read -r version; do
                [[ $version == 7.8.12 ]] && continue
                [[ $output == *"test-docker-release@${version} already exists in test-release-bundles-v2. Not creating another copy."* ]]
            done < <(printf '%s\n' "$versions" | tr ',' '\n')
        fi
    done <<'EOF'
NONE	0
7.8.12	0
quay-1	1
openshift-2	1
quay-1,openshift-1,quay-openshift-1,openshift-2	1
7.8.12,quay-1	1
INVALID	1
EOF
}
