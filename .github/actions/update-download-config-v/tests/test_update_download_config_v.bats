#!/usr/bin/env bats

PRODUCT="Aerospike Go Client Library"
MODULE="github.com/aerospike/aerospike-client-go"

setup() {
    ACTION_DIR="${BATS_TEST_DIRNAME}/.."
    SCRIPT="${ACTION_DIR}/update-download-config-v.sh"
    FIXTURE="${BATS_TEST_DIRNAME}/fixtures/download.config.js"
    CONFIG="${BATS_TEST_TMPDIR}/download.config.js"
    cp "$FIXTURE" "$CONFIG"
    export GITHUB_OUTPUT="${BATS_TEST_TMPDIR}/output"
    : >"$GITHUB_OUTPUT"
    export RUNNER_TEMP="$BATS_TEST_TMPDIR"

    export PROXY_DIR="${BATS_TEST_TMPDIR}/proxy"
    export GO_PROXY_URL="https://proxy.test"
    mkdir -p "${BATS_TEST_TMPDIR}/bin" "$PROXY_DIR"
    cat >"${BATS_TEST_TMPDIR}/bin/curl" <<'STUB'
#!/usr/bin/env bash
out="" url=""
while [[ $# -gt 0 ]]; do
    case "$1" in
    -o) out="$2"; shift 2 ;;
    -w | --retry) shift 2 ;;
    -*) shift ;;
    *) url="$1"; shift ;;
    esac
done
path="${PROXY_DIR}/${url#"$GO_PROXY_URL"/}"
if [[ -n ${PROXY_STATUS-} ]]; then
    printf '%s' "$PROXY_STATUS"
elif [[ -f $path ]]; then
    cp "$path" "$out"
    printf 200
else
    printf 404
fi
STUB
    chmod +x "${BATS_TEST_TMPDIR}/bin/curl"
    export PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

publish() {
    mkdir -p "${PROXY_DIR}/${MODULE}/v$1/@v"
    printf '{"Version":"%s"}' "$2" >"${PROXY_DIR}/${MODULE}/v$1/@latest"
    printf '{"Version":"%s"}' "$2" >"${PROXY_DIR}/${MODULE}/v$1/@v/$2.info"
}

stanza() {
    awk -v name="fullName: \"$1\"" '
        /^[[:space:]]*fullName:/ { inside = index($0, name) > 0 }
        inside' "$CONFIG"
}

@test "sets the major version in description, apiDocumentation and artifacts and nowhere else" {
    local cases=(
        "v9.0.0|v9.0.0|9"
        "9.0.3|v9.0.3|9"
        "v10.1.0|v10.1.0|10"
        "|v9.2.0|9"
    )
    local row version published major
    for row in "${cases[@]}"; do
        IFS='|' read -r version published major <<<"$row"
        cp "$FIXTURE" "$CONFIG"
        : >"$GITHUB_OUTPUT"
        rm -rf "${PROXY_DIR:?}"/*
        publish "$major" "$published"

        run "$SCRIPT" --file "$CONFIG" --product "$PRODUCT" --version "$version"
        [ "$status" -eq 0 ] || {
            echo "$row: $output"
            false
        }
        [ "$(stanza "$PRODUCT" | grep -cF "${MODULE}/v${major}")" -eq 3 ]
        ! stanza "$PRODUCT" | grep -qE "${MODULE}/v8([^0-9]|$)" || false
        [ "$(diff "$FIXTURE" "$CONFIG" | grep -c '^>')" -eq 3 ]
        grep -q "go get ${MODULE}/v${major}\\\\n" "$CONFIG"
        grep -q "pkg.go.dev/${MODULE}/v${major}?tab=versions" "$CONFIG"
        grep -qx "previous-major=8" "$GITHUB_OUTPUT"
        grep -qx "major=${major}" "$GITHUB_OUTPUT"
        grep -qx "changed=true" "$GITHUB_OUTPUT"
        grep -qx "module=${MODULE}" "$GITHUB_OUTPUT"
        grep -qx "download-path=/download/client/go/" "$GITHUB_OUTPUT"
    done
}

@test "without --version, skips major versions that have only pre-releases and selects the newest release" {
    local cases=(
        "v9.1.0 v10.0.0-beta.1|9"
        "v9.1.0 v10.0.0|10"
        "v9.0.0-rc.1 v10.0.0|8"
    )
    local row latest major m v
    for row in "${cases[@]}"; do
        IFS='|' read -r latest major <<<"$row"
        cp "$FIXTURE" "$CONFIG"
        : >"$GITHUB_OUTPUT"
        rm -rf "${PROXY_DIR:?}"/*
        m=9
        for v in $latest; do
            publish "$m" "$v"
            m=$((m + 1))
        done

        run "$SCRIPT" --file "$CONFIG" --product "$PRODUCT"
        [ "$status" -eq 0 ]
        grep -qx "major=${major}" "$GITHUB_OUTPUT" || {
            echo "$row: $(cat "$GITHUB_OUTPUT")"
            false
        }
    done
}

@test "the current or an older major version leaves the file unchanged" {
    local version
    for version in v8.0.0 8.4.1 v7.10.2 ""; do
        : >"$GITHUB_OUTPUT"
        run "$SCRIPT" --file "$CONFIG" --product "$PRODUCT" --version "$version"
        [ "$status" -eq 0 ]
        cmp -s "$FIXTURE" "$CONFIG"
        grep -qx "changed=false" "$GITHUB_OUTPUT"
        grep -qx "major=8" "$GITHUB_OUTPUT"
    done
}

@test "fails without changing the file" {
    publish 9 v9.0.0
    local cases=(
        "${PRODUCT}|9.0|not MAJOR.MINOR.PATCH"
        "${PRODUCT}|v9.0.0-rc.1|pre-release"
        "${PRODUCT}|9.0.0;rm|not MAJOR.MINOR.PATCH"
        "${PRODUCT}|v9.0.1|version not in the proxy"
        "${PRODUCT}|v11.0.0|major version not in the proxy"
        "Aerospike Go|v9.0.0|no stanza"
        "Aerospike Java SDK|v9.0.0|apiDocumentation is not pkg.go.dev"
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

    PROXY_STATUS=500 run "$SCRIPT" --file "$CONFIG" --product "$PRODUCT"
    [ "$status" -ne 0 ]
    PROXY_STATUS=000 run "$SCRIPT" --file "$CONFIG" --product "$PRODUCT"
    [ "$status" -ne 0 ]
    cmp -s "$FIXTURE" "$CONFIG"
}

@test "leaves the Go Proxy Client Library stanza unchanged and refuses to update it" {
    local proxy="${BATS_TEST_TMPDIR}/proxy-stanza.js" before="${BATS_TEST_TMPDIR}/before.js" at
    cat >"$proxy" <<'JS'
                {
                    fullName: "Aerospike Go Proxy Client Library",
                    shortName: "Go Proxy Client Library",
                    value: "aerospike-proxy-client-go",
                    param: "proxy_go",
                    minVersion: "6.14.0",
                    github: true,
                    description:
                        "is a database proxy client library for use with our cloud-based database-as-a-service (DBaaS) servers.\n\nGo Proxy Client Library is available via Github. Run the following to install the library using `go get`:\n\n```\ngo get github.com/aerospike/aerospike-client-go/v8@v8.10.0\n```",
                    apiDocumentation: "https://pkg.go.dev/github.com/aerospike/aerospike-client-go",
                    releaseNotes:
                        "https://download.aerospike.com/download/client/proxy-client-go/notes.html#[VERSION]",
                },
JS
    at="$(grep -n 'fullName: "Aerospike C# Client Library"' "$CONFIG" | cut -d: -f1)"
    sed -i "$((at - 2))r ${proxy}" "$CONFIG"
    cp "$CONFIG" "$before"
    publish 9 v9.0.0

    run "$SCRIPT" --file "$CONFIG" --product "$PRODUCT" --version v9.0.0
    [ "$status" -eq 0 ]
    [ "$(diff "$before" "$CONFIG" | grep -c '^>')" -eq 3 ]
    diff <(CONFIG="$before" stanza "Aerospike Go Proxy Client Library") <(stanza "Aerospike Go Proxy Client Library")

    cp "$before" "$CONFIG"
    run "$SCRIPT" --file "$CONFIG" --product "Aerospike Go Proxy Client Library" --version v9.0.0
    [ "$status" -ne 0 ]
    cmp -s "$before" "$CONFIG"
}

@test "fails when the three fields do not all reference the current major version" {
    publish 9 v9.0.0
    local cases=(
        's#aerospike-client-go/v8?tab=versions#aerospike-client-go/v7?tab=versions#|artifacts has another major version'
        's#^\(\s*\)artifacts:#\1downloads:#|artifacts missing'
        's#releaseNotes: "https://github.com/aerospike/aerospike-client-go/releases/"#releaseNotes: "https://pkg.go.dev/github.com/aerospike/aerospike-client-go/v8"#|another field references the module'
    )
    local row expr reason
    for row in "${cases[@]}"; do
        IFS='|' read -r expr reason <<<"$row"
        cp "$FIXTURE" "$CONFIG"
        sed -i "$expr" "$CONFIG"
        ! cmp -s "$FIXTURE" "$CONFIG" || false
        cp "$CONFIG" "${BATS_TEST_TMPDIR}/before.js"

        run "$SCRIPT" --file "$CONFIG" --product "$PRODUCT" --version v9.0.0
        [ "$status" -ne 0 ] || {
            echo "accepted: $reason"
            false
        }
        cmp -s "${BATS_TEST_TMPDIR}/before.js" "$CONFIG"
    done
}

@test "open pull request step commits to a new branch unless a pull request for the major version exists" {
    yq -r '.runs.steps[] | select(.name == "Open pull request") | .run' "${ACTION_DIR}/action.yaml" \
        >"${BATS_TEST_TMPDIR}/open-pr.sh"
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
    export GH_LOG="${BATS_TEST_TMPDIR}/gh.log" PUT_BODY="${BATS_TEST_TMPDIR}/put.json"
    export REPO=citrusleaf/aerospike-websites CONFIG_PATH=apps/www/src/components/DownloadSection/download.config.js
    export BASE_SHA=base123 BLOB_SHA=blob456 PRODUCT PREVIOUS_MAJOR=8 MAJOR=9 MODULE DOWNLOAD_PATH=/download/client/go/
    export GITHUB_SERVER_URL=https://github.com GITHUB_REPOSITORY=aerospike/aerospike-client-go GITHUB_RUN_ID=1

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
    grep -q "ref=refs/heads/download-config-v/aerospike-go-client-library-v9 -f sha=base123" "$GH_LOG"
    [ "$(jq -r '.branch' "$PUT_BODY")" = "download-config-v/aerospike-go-client-library-v9" ]
    [ "$(jq -r '.sha' "$PUT_BODY")" = "blob456" ]
    jq -r '.content' "$PUT_BODY" | base64 -d | cmp -s - "$CONFIG"
    grep -qF -- "--title Update Aerospike Go Client Library download page go get ${MODULE}/v9 " "$GH_LOG"
    grep -qF "https://aerospike.com/download/client/go/ shows" "$GH_LOG"
}
