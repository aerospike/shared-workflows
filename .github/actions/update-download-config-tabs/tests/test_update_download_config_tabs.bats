#!/usr/bin/env bats

setup() {
    ACTION_DIR="${BATS_TEST_DIRNAME}/.."
    SCRIPT="${ACTION_DIR}/update-download-config-tabs.sh"
    FIXTURE="${BATS_TEST_DIRNAME}/fixtures/download.config.js"
    CONFIG="${BATS_TEST_TMPDIR}/download.config.js"
    cp "$FIXTURE" "$CONFIG"
    export GITHUB_OUTPUT="${BATS_TEST_TMPDIR}/output"
    : >"$GITHUB_OUTPUT"
}

stanza() {
    awk -v name="fullName: \"$1\"" '
        /^[[:space:]]*fullName:/ { inside = index($0, name) > 0 }
        inside' "$CONFIG"
}

@test "sets the version on every tab of the named stanza and nowhere else" {
    local cases=(
        "Aerospike Java Client Library|10.6.0|10.7.0|aerospike-client-jdk21"
        "Aerospike Java SDK|1.1.0|1.2.0|aerospike-client-sdk"
        "Aerospike Java SDK|1.1.0|2.0.0-alpha.1|aerospike-client-sdk"
    )
    local row product old new artifact
    for row in "${cases[@]}"; do
        IFS='|' read -r product old new artifact <<<"$row"
        cp "$FIXTURE" "$CONFIG"
        : >"$GITHUB_OUTPUT"

        run "$SCRIPT" --file "$CONFIG" --product "$product" --version "$new"
        [ "$status" -eq 0 ]

        [ "$(stanza "$product" | grep -E '^[[:space:]]*code:' | grep -c "$artifact.*$new")" -eq 5 ]
        ! stanza "$product" | grep -E '^[[:space:]]*code:' | grep -qF "$old"
        [ "$(diff "$FIXTURE" "$CONFIG" | grep -c '^>')" -eq 5 ]
        grep -qx "previous-version=$old" "$GITHUB_OUTPUT"
        grep -qx "version=$new" "$GITHUB_OUTPUT"
        grep -qx "changed=true" "$GITHUB_OUTPUT"
    done
}

@test "the current version leaves the file unchanged" {
    run "$SCRIPT" --file "$CONFIG" --product "Aerospike Java SDK" --version 1.1.0
    [ "$status" -eq 0 ]
    cmp -s "$FIXTURE" "$CONFIG"
    grep -qx "changed=false" "$GITHUB_OUTPUT"
}

@test "fails without changing the file" {
    local cases=(
        "Aerospike Java SDK|1.0.9|older version"
        "Aerospike Java SDK|1.1.0-rc.1|pre-release of the current version"
        "Aerospike Java SDK|1.2|not semver"
        "Aerospike Java SDK|1.2.0;rm|not semver"
        "Aerospike Java|1.2.0|no stanza"
        "AVS CLI Tool (asvec)|1.2.0|commented-out stanza"
    )
    local row product version reason
    for row in "${cases[@]}"; do
        IFS='|' read -r product version reason <<<"$row"
        run "$SCRIPT" --file "$CONFIG" --product "$product" --version "$version"
        [ "$status" -ne 0 ] || {
            echo "accepted: $reason"
            false
        }
        cmp -s "$FIXTURE" "$CONFIG"
    done
}

@test "fails when a tab of the stanza has a different version" {
    sed -i 's/"aerospike-client-sdk" % "1.1.0"/"aerospike-client-sdk" % "1.0.0"/' "$CONFIG"
    cp "$CONFIG" "${BATS_TEST_TMPDIR}/before.js"

    run "$SCRIPT" --file "$CONFIG" --product "Aerospike Java SDK" --version 1.2.0
    [ "$status" -ne 0 ]
    cmp -s "${BATS_TEST_TMPDIR}/before.js" "$CONFIG"
}

@test "fails when two uncommented stanzas have the same fullName" {
    stanza "Aerospike Java SDK" >>"$CONFIG"
    run "$SCRIPT" --file "$CONFIG" --product "Aerospike Java SDK" --version 1.2.0
    [ "$status" -ne 0 ]
}

@test "without --version, selects the newest release folder in the JFrog repository" {
    local dir="${BATS_TEST_TMPDIR}/jfrog/api/storage/clients-maven-prod-public-local/com/aerospike"
    mkdir -p "$dir"
    cat >"${dir}/aerospike-client-jdk21" <<'JSON'
{
  "repo": "clients-maven-prod-public-local",
  "children": [
    { "uri": "/10.5.0-SNAPSHOT_af151c6f779fd1316f6e0acc6dd7f33e18b42685", "folder": true },
    { "uri": "/10.6.0", "folder": true },
    { "uri": "/10.10.0", "folder": true },
    { "uri": "/10.11.0-rc.1", "folder": true },
    { "uri": "/10.9.0", "folder": true },
    { "uri": "/10.12.0", "folder": false }
  ]
}
JSON
    export JFROG_URL="file://${BATS_TEST_TMPDIR}/jfrog"

    run "$SCRIPT" --file "$CONFIG" --product "Aerospike Java Client Library" --jf-repo clients-maven-prod-public-local
    [ "$status" -eq 0 ]
    grep -qx "version=10.10.0" "$GITHUB_OUTPUT"

    cp "$FIXTURE" "$CONFIG"
    local args
    for args in "" "--jf-repo missing-repo"; do
        # shellcheck disable=SC2086
        run "$SCRIPT" --file "$CONFIG" --product "Aerospike Java Client Library" $args
        [ "$status" -ne 0 ] || {
            echo "accepted: '$args'"
            false
        }
        cmp -s "$FIXTURE" "$CONFIG"
    done
}

@test "version_gt orders releases and pre-releases" {
    # shellcheck source=/dev/null
    source "$SCRIPT"
    local cases=(
        "1.2.0 1.1.0 0"
        "1.10.0 1.9.0 0"
        "10.7.0 10.6.0 0"
        "1.1.0 1.1.0 1"
        "1.0.9 1.1.0 1"
        "1.2.0 1.2.0-rc.1 0"
        "1.2.0-rc.1 1.2.0 1"
        "1.2.0-rc.2 1.2.0-rc.1 0"
        "1.2.0-alpha.1 1.1.0 0"
    )
    local row a b expected
    for row in "${cases[@]}"; do
        read -r a b expected <<<"$row"
        run version_gt "$a" "$b"
        [ "$status" -eq "$expected" ] || {
            echo "version_gt $a $b returned $status"
            false
        }
    done
}

@test "open pull request step commits to a new branch unless a pull request for the version exists" {
    yq -r '.runs.steps[] | select(.name == "Open pull request") | .run' "${ACTION_DIR}/action.yaml" \
        >"${BATS_TEST_TMPDIR}/open-pr.sh"
    mkdir -p "${BATS_TEST_TMPDIR}/bin"
    cat >"${BATS_TEST_TMPDIR}/bin/gh" <<'STUB'
#!/usr/bin/env bash
echo "gh $*" >>"$GH_LOG"
case "$*" in
"pr list"*) echo "${EXISTING_PR-}" ;;
"api repos/"*"/git/ref/heads/"*) exit 1 ;;
"api -X PUT"*) cat >"$PUT_BODY" ;;
"pr create"*) echo "https://github.com/citrusleaf/aerospike-websites/pull/2" ;;
esac
STUB
    chmod +x "${BATS_TEST_TMPDIR}/bin/gh"
    export PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" RUNNER_TEMP="$BATS_TEST_TMPDIR"
    export GH_LOG="${BATS_TEST_TMPDIR}/gh.log" PUT_BODY="${BATS_TEST_TMPDIR}/put.json"
    export REPO=citrusleaf/aerospike-websites CONFIG_PATH=apps/www/src/components/DownloadSection/download.config.js
    export BASE_SHA=base123 BLOB_SHA=blob456 PRODUCT="Aerospike Java SDK" PREVIOUS_VERSION=1.1.0 VERSION=1.2.0
    export GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=aerospike/aerospike-client-java-sdk GITHUB_RUN_ID=1

    local cases=(
        "|https://github.com/citrusleaf/aerospike-websites/pull/2|3"
        "https://github.com/citrusleaf/aerospike-websites/pull/1|https://github.com/citrusleaf/aerospike-websites/pull/1|0"
    )
    local row existing expected_url expected_writes
    for row in "${cases[@]}"; do
        IFS='|' read -r existing expected_url expected_writes <<<"$row"
        : >"$GH_LOG"
        : >"$GITHUB_OUTPUT"
        rm -f "$PUT_BODY"

        EXISTING_PR="$existing" run bash -euo pipefail "${BATS_TEST_TMPDIR}/open-pr.sh"
        [ "$status" -eq 0 ]
        grep -qx "pr-url=${expected_url}" "$GITHUB_OUTPUT"
        [ "$(grep -cE '^gh (api -X (POST|PUT)|pr create)' "$GH_LOG")" -eq "$expected_writes" ]
    done

    EXISTING_PR="" run bash -euo pipefail "${BATS_TEST_TMPDIR}/open-pr.sh"
    grep -q "ref=refs/heads/download-config-tabs/aerospike-java-sdk-1.2.0 -f sha=base123" "$GH_LOG"
    [ "$(jq -r '.branch' "$PUT_BODY")" = "download-config-tabs/aerospike-java-sdk-1.2.0" ]
    [ "$(jq -r '.sha' "$PUT_BODY")" = "blob456" ]
    jq -r '.content' "$PUT_BODY" | base64 -d | cmp -s - "$CONFIG"
}
