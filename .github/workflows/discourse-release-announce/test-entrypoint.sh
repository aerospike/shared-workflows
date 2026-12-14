#!/usr/bin/env bash
# Offline tests. curl is replaced by tests/curl via PATH.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")" && pwd)
export PATH="$ROOT/tests:${PATH}"
unset DISCOURSE_API_KEY DISCOURSE_API_USERNAME || true

TRINO_URL="https://aerospike.com/docs/connectors/trino/release-notes/#connect-for-trino-480"
TRINO_TITLE="Aerospike Connect for Trino 4.8.0 (October 21, 2026)"
TRINO_BODY="[Aerospike Connect for Trino version 4.8.0](${TRINO_URL}) was released on October 21, 2026."

failures=0

ok() {
    echo "ok  $1"
}

bad() {
    echo "FAIL $1" >&2
    failures=$((failures + 1))
}

new_case() {
    local dir
    dir=$(mktemp -d)
    : >"$dir/log"
    : >"$dir/headers"
    : >"$dir/body"
    : >"$dir/outputs"
    echo "$dir"
}

run_case() {
    local dir="$1"
    shift
    set +e
    env \
        GITHUB_OUTPUT="$dir/outputs" \
        MOCK_LOG="$dir/log" \
        MOCK_HEADERS="$dir/headers" \
        MOCK_BODY="$dir/body" \
        "$@" \
        bash "$ROOT/entrypoint.sh" >"$dir/stdout" 2>"$dir/stderr"
    echo $? >"$dir/status"
    set -e
}

status_of() {
    cat "$1/status"
}

contains() {
    local file="$1"
    local text="$2"
    grep -F -q -- "$text" "$file"
}

excludes() {
    local file="$1"
    local text="$2"
    ! grep -F -q -- "$text" "$file"
}

# 1. Dry run reproduces the Connect for Trino 4.8.0 topic and does not post.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="Connect for Trino" \
    VERSION="4.8.0" \
    RELEASE_DATE="2026-10-21" \
    RELEASE_NOTES_URL="$TRINO_URL"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: $TRINO_TITLE" \
    && contains "$dir/stdout" "Body: $TRINO_BODY" \
    && contains "$dir/stdout" "Dry run: not posting." \
    && contains "$dir/outputs" "action=dry-run" \
    && contains "$dir/log" "/search.json" \
    && excludes "$dir/log" "/posts.json"; then
    ok "trino dry-run"
else
    bad "trino dry-run"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 2. An existing topic is left in place.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=exists \
    MOCK_TITLE="$TRINO_TITLE" \
    PRODUCT="Connect for Trino" \
    VERSION="4.8.0" \
    RELEASE_DATE="2026-10-21" \
    RELEASE_NOTES_URL="$TRINO_URL"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Topic already exists; leaving it in place: https://discuss.aerospike.com/t/aerospike-connect-for-trino-4-8-0-october-21-2026/13145" \
    && contains "$dir/outputs" "action=skipped" \
    && excludes "$dir/log" "/posts.json"; then
    ok "existing topic skipped"
else
    bad "existing topic skipped"
    cat "$dir/stdout" "$dir/stderr" "$dir/log" >&2
fi

# 3. if-exists=fail stops when the title is already posted.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    IF_EXISTS=fail \
    MOCK_MODE=fail-exists \
    MOCK_TITLE="$TRINO_TITLE" \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    DISCOURSE_API_USERNAME="release-announcement" \
    PRODUCT="Connect for Trino" \
    VERSION="4.8.0" \
    RELEASE_DATE="2026-10-21" \
    RELEASE_NOTES_URL="$TRINO_URL"
if [[ $(status_of "$dir") -eq 1 ]] \
    && contains "$dir/stderr" "already exists" \
    && excludes "$dir/log" "/posts.json"; then
    ok "existing topic fails when asked"
else
    bad "existing topic fails when asked"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 4. A live post sends the topic JSON and keeps the API key out of the logs.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    MOCK_MODE=post \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    DISCOURSE_API_USERNAME="release-announcement" \
    PRODUCT="Example" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="https://example.com/notes"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike Example 1.0.0 (December 9, 2026)" \
    && contains "$dir/stdout" "Created https://discuss.aerospike.com/t/aerospike-example-1-0-0-december-9-2026/14000" \
    && contains "$dir/outputs" "action=created" \
    && contains "$dir/headers" "Api-Key: super-secret-discourse-key" \
    && contains "$dir/headers" "Api-Username: release-announcement" \
    && excludes "$dir/stdout" "super-secret-discourse-key" \
    && excludes "$dir/stderr" "super-secret-discourse-key" \
    && python3 -c '
import json, sys
body = json.load(open(sys.argv[1], encoding="utf-8"))
assert body["title"] == "Aerospike Example 1.0.0 (December 9, 2026)"
assert body["raw"] == "[Aerospike Example version 1.0.0](https://example.com/notes) was released on December 9, 2026."
assert body["category"] == 152
assert body["external_id"].startswith("asrel-")
assert len(body["external_id"]) == 38
assert "super-secret-discourse-key" not in json.dumps(body)
' "$dir/body"
then
    ok "live post"
else
    bad "live post"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 5. Versions that contain commas stay inside the JSON string.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    MOCK_MODE=post \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    DISCOURSE_API_USERNAME="release-announcement" \
    PRODUCT="Database" \
    VERSION="8.2.0.2, 8.1.2.6" \
    RELEASE_DATE="2026-11-20" \
    RELEASE_NOTES_URL="https://aerospike.com/docs/database/release/8-2-0-2/"
if [[ $(status_of "$dir") -eq 0 ]] && python3 -c '
import json, sys
body = json.load(open(sys.argv[1], encoding="utf-8"))
assert body["title"] == "Aerospike Database 8.2.0.2, 8.1.2.6 (November 20, 2026)"
assert body["raw"].startswith("[Aerospike Database version 8.2.0.2, 8.1.2.6](")
' "$dir/body"
then
    ok "comma in version"
else
    bad "comma in version"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 6. Live post without a key does not call the create endpoint.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    MOCK_MODE=post \
    PRODUCT="Example" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="https://example.com/notes"
if [[ $(status_of "$dir") -eq 1 ]] \
    && contains "$dir/stderr" "DISCOURSE_API_KEY is not set" \
    && excludes "$dir/log" "/posts.json"; then
    ok "missing key"
else
    bad "missing key"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 7. Live post without a username does not call the create endpoint.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    MOCK_MODE=post \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    PRODUCT="Example" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="https://example.com/notes"
if [[ $(status_of "$dir") -eq 1 ]] \
    && contains "$dir/stderr" "API username is empty" \
    && excludes "$dir/log" "/posts.json"; then
    ok "missing username"
else
    bad "missing username"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 8. Category permission errors stay visible.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    MOCK_MODE=forbidden \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    DISCOURSE_API_USERNAME="release-announcement" \
    PRODUCT="Example" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="https://example.com/notes"
if [[ $(status_of "$dir") -eq 1 ]] && contains "$dir/stderr" "needs permission to create topics"; then
    ok "forbidden"
else
    bad "forbidden"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 9. A taken idempotency key resolves to the existing topic.
taken_title="Aerospike Example 1.0.0 (December 9, 2026)"
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    MOCK_MODE=external-taken \
    MOCK_TITLE="$taken_title" \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    DISCOURSE_API_USERNAME="release-announcement" \
    PRODUCT="Example" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="https://example.com/notes"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "https://discuss.aerospike.com/t/aerospike-example-already-posted/14001" \
    && contains "$dir/outputs" "action=skipped" \
    && contains "$dir/log" "/t/external_id/asrel-"; then
    ok "idempotency key"
else
    bad "idempotency key"
    cat "$dir/stdout" "$dir/stderr" "$dir/log" >&2
fi

# 10. Reject dates, non-https links, and characters that break Markdown.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    PRODUCT="Example" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-13-01" \
    RELEASE_NOTES_URL="https://example.com/notes"
if [[ $(status_of "$dir") -eq 1 ]] && excludes "$dir/log" "http" && contains "$dir/stderr" "YYYY-MM-DD"; then
    ok "bad date"
else
    bad "bad date"
    cat "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    PRODUCT="Example" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="http://example.com/notes"
if [[ $(status_of "$dir") -eq 1 ]] && contains "$dir/stderr" "https URL"; then
    ok "http url rejected"
else
    bad "http url rejected"
    cat "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    PRODUCT='Connect "for" Trino' \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="https://example.com/notes"
if [[ $(status_of "$dir") -eq 1 ]] && contains "$dir/stderr" "Product contains characters"; then
    ok "quote in product rejected"
else
    bad "quote in product rejected"
    cat "$dir/stderr" >&2
fi

# 11. Optional link text and title overrides.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="Rust client" \
    VERSION="v3.1.0" \
    RELEASE_DATE="2026-12-09" \
    RELEASE_NOTES_URL="https://github.com/aerospike/aerospike-client-rust/releases/tag/v3.1.0" \
    LINK_TEXT="Aerospike Rust client version v3.1.0" \
    TITLE_OVERRIDE="Aerospike Rust Client Release v3.1.0 (December 9, 2026)"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike Rust Client Release v3.1.0 (December 9, 2026)" \
    && contains "$dir/stdout" "Body: [Aerospike Rust client version v3.1.0](https://github.com/aerospike/aerospike-client-rust/releases/tag/v3.1.0) was released on December 9, 2026."; then
    ok "title and link overrides"
else
    bad "title and link overrides"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

# 12. Catalog keys pick the procedure's title and body phrases.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="tools" \
    VERSION="12.0.2" \
    RELEASE_DATE="2025-09-12" \
    RELEASE_NOTES_URL="https://aerospike.com/docs/database/tools/release-notes#tools-1202"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike Tools Release 12.0.2 (September 12, 2025)" \
    && contains "$dir/stdout" "Body: [Aerospike Tools version 12.0.2](https://aerospike.com/docs/database/tools/release-notes#tools-1202) was released on September 12, 2025." \
    && contains "$dir/stderr" "Catalog key: tools"; then
    ok "tools catalog"
else
    bad "tools catalog"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="c-client" \
    VERSION="7.2.1" \
    RELEASE_DATE="2025-09-30" \
    RELEASE_NOTES_URL="https://example.com/c-client"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike C Client Release 7.2.1 (September 30, 2025)" \
    && contains "$dir/stdout" "Body: [Aerospike C client version 7.2.1](https://example.com/c-client) was released on September 30, 2025."; then
    ok "c client catalog"
else
    bad "c client catalog"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="connect-elasticsearch" \
    VERSION="2.2.12" \
    RELEASE_DATE="2025-11-11" \
    RELEASE_NOTES_URL="https://example.com/elasticsearch"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike Connect for Elasticsearch Release 2.2.12 (November 11, 2025)" \
    && contains "$dir/stdout" "Body: [Aerospike Connect for Elasticsearch Release 2.2.12](https://example.com/elasticsearch) was released on November 11, 2025."; then
    ok "elasticsearch keeps Release in the link"
else
    bad "elasticsearch keeps Release in the link"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="kubernetes-operator-helm" \
    VERSION="1.0.1" \
    RELEASE_DATE="2021-04-21" \
    RELEASE_NOTES_URL="https://example.com/helm"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike Kubernetes Operator Helm Chart 1.0.1 & Aerospike Operator (Custom Resource) Helm Chart 1.0.1 (April 21, 2021)" \
    && contains "$dir/stdout" "Body: [Aerospike Kubernetes Operator Helm Chart version 1.0.1 and Aerospike Operator (Custom Resource) Helm Chart version 1.0.1](https://example.com/helm) were released on April 21, 2021."; then
    ok "helm charts use were"
else
    bad "helm charts use were"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="csharp-client" \
    VERSION="8.2.0" \
    RELEASE_DATE="2025-09-04" \
    RELEASE_NOTES_URL="https://example.com/csharp"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike C# Client Release 8.2.0 (September 4, 2025)" \
    && contains "$dir/stdout" "Body: [Aerospike C# client version 8.2.0](https://example.com/csharp) was released on September 4, 2025." \
    && contains "$dir/log" "Aerospike+C+Client" \
    && excludes "$dir/log" "C%23"; then
    ok "csharp search"
else
    bad "csharp search"
    cat "$dir/stdout" "$dir/stderr" "$dir/log" >&2
fi

# 14. Database hotfix sorts the title up and the body down.
dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="database-hotfix" \
    VERSION="8.1.0.1, 7.0.0.26" \
    RELEASE_DATE="2025-09-15" \
    RELEASE_NOTES_URL="https://aerospike.com/docs/database/release/8-1-0-1/ https://aerospike.com/docs/database/release/7-0-0-26/"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike Database 7.0.0.26, 8.1.0.1 Hotfix Release (September 15, 2025)" \
    && contains "$dir/stdout" "a 8.1.0.X version." \
    && contains "$dir/stdout" "a 7.0.0.X version." \
    && python3 -c '
import sys
text = open(sys.argv[1], encoding="utf-8").read()
body = text.split("Body: ", 1)[1].split("Idempotency key:", 1)[0]
first, second = body.strip().split("\n\n")
assert first.startswith("[Aerospike Database 8.1.0.1]")
assert "8-1-0-1" in first
assert second.startswith("[Aerospike Database 7.0.0.26]")
assert "7-0-0-26" in second
' "$dir/stdout"
then
    ok "database hotfix order"
else
    bad "database hotfix order"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    PRODUCT="hotfix" \
    VERSION="8.1.0.1, 7.0.0.26" \
    RELEASE_DATE="2025-09-15" \
    RELEASE_NOTES_URL="https://aerospike.com/docs/database/release/8-1-0-1/"
if [[ $(status_of "$dir") -eq 1 ]] && contains "$dir/stderr" "one release-notes URL per version"; then
    ok "hotfix url count"
else
    bad "hotfix url count"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=true \
    MOCK_MODE=empty \
    PRODUCT="backup-cli" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-01-05" \
    RELEASE_NOTES_URL="https://example.com/backup-cli"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/stdout" "Title: Aerospike Backup CLI 1.0.0 (January 5, 2026)" \
    && contains "$dir/stdout" "Dry run: not posting." \
    && contains "$dir/stderr" "Internal Only"; then
    ok "internal dry-run"
else
    bad "internal dry-run"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    MOCK_MODE=post \
    PRODUCT="backup-cli" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-01-05" \
    RELEASE_NOTES_URL="https://example.com/backup-cli" \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    DISCOURSE_API_USERNAME="release-announcement"
if [[ $(status_of "$dir") -eq 1 ]] \
    && contains "$dir/stderr" "Refusing to post backup-cli" \
    && excludes "$dir/log" "/posts.json" \
    && excludes "$dir/log" "/search.json"; then
    ok "internal live blocked"
else
    bad "internal live blocked"
    cat "$dir/stdout" "$dir/stderr" "$dir/log" >&2
fi

dir=$(new_case)
run_case "$dir" \
    DRY_RUN=false \
    ALLOW_INTERNAL=true \
    MOCK_MODE=post \
    PRODUCT="backup-cli" \
    VERSION="1.0.0" \
    RELEASE_DATE="2026-01-05" \
    RELEASE_NOTES_URL="https://example.com/backup-cli" \
    DISCOURSE_API_KEY="super-secret-discourse-key" \
    DISCOURSE_API_USERNAME="release-announcement"
if [[ $(status_of "$dir") -eq 0 ]] \
    && contains "$dir/log" "/posts.json" \
    && contains "$dir/outputs" "action=created"; then
    ok "internal allowed"
else
    bad "internal allowed"
    cat "$dir/stdout" "$dir/stderr" >&2
fi

if [[ $failures -eq 0 ]]; then
    echo "All entrypoint tests passed."
else
    echo "$failures test(s) failed." >&2
    exit 1
fi
