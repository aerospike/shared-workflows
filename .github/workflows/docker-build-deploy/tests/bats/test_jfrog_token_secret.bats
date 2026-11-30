#!/usr/bin/env bats

WORKFLOW="${BATS_TEST_DIRNAME}/../../../reusable_docker-build-deploy.yaml"

setup_file() {
    export SCRIPT_UNDER_TEST="${BATS_FILE_TMPDIR}/check.sh"
    yq -r '.jobs."parse-platforms".steps[] | select(.name == "Check jfrog-token-secret") | .run' \
        "$WORKFLOW" > "$SCRIPT_UNDER_TEST"
}

# check <jfrog-token-secret> <jf-go-repo>
check() {
    JFROG_TOKEN_SECRET="$1" JF_GO_REPO="$2" run bash "$SCRIPT_UNDER_TEST"
}

@test "jfrog-token-secret false is rejected only when jf-go-repo is set" {
    check false platforms-go-virtual
    [ "$status" -eq 1 ]
    [[ $output == "::error::jfrog-token-secret is false"* ]]

    check true platforms-go-virtual
    [ "$status" -eq 0 ]

    check false ''
    [ "$status" -eq 0 ]
}
