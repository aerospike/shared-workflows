#!/usr/bin/env bats
# Tests for resolving the server image to a digest-pinned reference.

GIT_ROOT="$(git rev-parse --show-toplevel)"
ACTION_DIR="$GIT_ROOT/.github/actions/setup-aerospike-server"
RESOLVE="$ACTION_DIR/resolve-server-image.sh"

DIGEST="sha256:3b580805415c2d9252f4735f4030a5161a9b6d05f5b91ed71d9e6d4b2190af47"
PINNED="sha256:7144a0f1bf0d7e6f7d0b728b265e85e28a14d63666d1ecf81716358c452ad7f7"

setup() {
    TEST_TMPDIR="$(mktemp -d)"
    export TEST_TMPDIR
    mkdir -p "$TEST_TMPDIR/bin"
    export DOCKER_CALLS="$TEST_TMPDIR/docker-calls"
    export DOCKER_STDOUT="$DIGEST"
    export DOCKER_EXIT=0
    cat >"$TEST_TMPDIR/bin/docker" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$DOCKER_CALLS"
printf '%s' "$DOCKER_STDOUT"
exit "$DOCKER_EXIT"
EOF
    chmod +x "$TEST_TMPDIR/bin/docker"
    PATH="$TEST_TMPDIR/bin:$PATH"
}

teardown() {
    if [[ -n ${TEST_TMPDIR-} && -d $TEST_TMPDIR ]]; then
        rm -rf "$TEST_TMPDIR"
    fi
}

resolve() {
    "$RESOLVE" \
        --registry aerospike.jfrog.io \
        --repo database-docker-virtual/aerospike-server-enterprise \
        "$@"
}

@test "a tag resolves to the image pinned by the tag's digest" {
    run resolve --tag latest
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "image=aerospike.jfrog.io/database-docker-virtual/aerospike-server-enterprise@$DIGEST" ]
    [ "${lines[1]}" = "digest=$DIGEST" ]
    grep -qx "buildx imagetools inspect aerospike.jfrog.io/database-docker-virtual/aerospike-server-enterprise:latest --format {{.Manifest.Digest}}" "$DOCKER_CALLS"
}

@test "a digest is used as given without a registry lookup" {
    run resolve --tag latest --digest "$PINNED"
    [ "$status" -eq 0 ]
    [ "${lines[0]}" = "image=aerospike.jfrog.io/database-docker-virtual/aerospike-server-enterprise@$PINNED" ]
    [ "${lines[1]}" = "digest=$PINNED" ]
    [ ! -e "$DOCKER_CALLS" ]
}

@test "a malformed digest fails" {
    run resolve --digest "sha256:abc"
    [ "$status" -ne 0 ]
    [[ "$output" == *"server-digest must be sha256:"* ]]
}

@test "a tag that does not resolve fails and names the image" {
    DOCKER_STDOUT="ERROR: not found"
    DOCKER_EXIT=1
    run resolve --tag no-such-tag
    [ "$status" -ne 0 ]
    [[ "$output" == *"could not resolve aerospike.jfrog.io/database-docker-virtual/aerospike-server-enterprise:no-such-tag"* ]]
}
