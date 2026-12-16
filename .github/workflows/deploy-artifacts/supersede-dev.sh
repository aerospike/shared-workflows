#!/usr/bin/env bash
set -euo pipefail

trap 'handle_error ${LINENO}' ERR

# shellcheck disable=SC2317
handle_error() {
    local exit_code=$?
    echo "Error: Command failed with exit code $exit_code at line $1" >&2
    exit 1
}

error() {
    echo "::error::${1-}"
    exit 1
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SCRIPT_DIR/../lib/jfrog-lifecycle.sh"

BUNDLE_NAME=""
VERSION=""
PROJECT=""
REASON=""
BUILD=""
LOG=""

show_help() {
    echo "Usage: $0 --bundle-name <name> --version <version> --project <project> --log <file> [OPTIONS]" >&2
    echo "" >&2
    echo "Reads a failed deploy's log for uploads that JFrog refused because a release bundle" >&2
    echo "version holds the path at DEV. When every refusal names an earlier build of this version" >&2
    echo "of this bundle, and the promotion records confirm it, removes those versions from DEV and" >&2
    echo "stores a supersede record. Exits non-zero, removing nothing, otherwise." >&2
    echo "" >&2
    echo "Required Arguments:" >&2
    echo "  --bundle-name <name>   Release bundle the version is released under" >&2
    echo "  --version <version>    Version being deployed" >&2
    echo "  --project <project>    JFrog project key" >&2
    echo "  --log <file>           Output of the failed deploy" >&2
    echo "" >&2
    echo "Options:" >&2
    echo "  --reason <reason>      Written to the supersede record. Default: Rebuild of <version>" >&2
    echo "  --build <name/number>  Build-info of the rebuild, written to the record" >&2
    echo "  --help                 Show this help" >&2
}

# Prints "<path> <bundle> <bundle version>" for each refused upload in the log.
refusals() {
    sed -nE 's/.*The artifact ([^ ]+) is protected by Release Bundle v2 ([^ :]+):([^ ]+) and cannot be deleted directly.*/\1 \2 \3/p' "$LOG" |
        LC_ALL=C sort -u
}

# Prints the paths, repo first, that the DEV promotions of a version hold.
dev_paths() {
    local version="$1" records="$2" id base
    base="lifecycle/api/v2/promotion/records/$(jfrog_uri_encode "$BUNDLE_NAME")/$(jfrog_uri_encode "$version")"
    for id in $(jq -r '.promotions[] | select(.status == "COMPLETED" and .environment == "DEV") | .created_millis' <<<"$records"); do
        jfrog_record_artifact_paths "${base}/${id}?project=$(jfrog_uri_encode "$PROJECT")" || return 1
    done
}

# Fails unless JFrog's records confirm that the version holds the path at DEV and was never released.
confirm() {
    local path="$1" version="$2" records released held
    records=$(jfrog_promotion_records "$BUNDLE_NAME" "$version" "$PROJECT") ||
        error "cannot read the promotion records for ${BUNDLE_NAME}/${version}"
    released=$(jq -r '[.promotions[] | select(.status == "COMPLETED"
        and (.environment == "PREVIEW" or .environment == "INTERNAL" or .environment == "PROD")) | .environment]
        | unique | join(", ")' <<<"$records")
    [[ -z $released ]] ||
        error "${BUNDLE_NAME}/${version} is released (${released}), so it cannot be replaced. Ship the fix as a new version"
    held=$(dev_paths "$version" "$records") ||
        error "cannot read the DEV promotions of ${BUNDLE_NAME}/${version}"
    grep -Fxq -- "$path" <<<"$held" ||
        error "JFrog refused ${path} for ${BUNDLE_NAME}/${version}, but no DEV promotion of that version lists it"
}

# Writes the supersede record and the run summary, then stores the record.
record() {
    local epoch file path reason
    epoch=$(jq -n 'now * 1000 | floor')
    file="${RUNNER_TEMP:-/tmp}/${epoch}-${VERSION}-DEV.json"
    path="release-evidence-local/evidence/supersede/${PROJECT}/${BUNDLE_NAME}/${VERSION}/DEV/${epoch}.json"
    jq -n \
        --arg project "$PROJECT" \
        --arg bundle "$BUNDLE_NAME" \
        --arg version "$VERSION" \
        --arg build "$BUILD" \
        --argjson epoch "$epoch" \
        --arg actor "${GITHUB_TRIGGERING_ACTOR-}" \
        --arg reason "$REASON" \
        --arg run "${GITHUB_SERVER_URL-}/${GITHUB_REPOSITORY-}/actions/runs/${GITHUB_RUN_ID-}/attempts/${GITHUB_RUN_ATTEMPT-}" \
        '{schema: "https://aerospike.com/schemas/supersede/v1", project: $project, bundle: $bundle,
          stage: "DEV", replaced: $ARGS.positional, replacedBy: $version, build: $build,
          at: ($epoch / 1000 | floor | todate), actor: $actor, reason: $reason, run: $run}' \
        --args "$@" >"$file"

    # A newline or | in the reason would break the table row.
    reason="${REASON//[$'\r\n']/ }"
    {
        echo "### Superseded at DEV"
        echo ""
        echo "| Field | Value |"
        echo "| --- | --- |"
        echo "| Bundle | ${BUNDLE_NAME} |"
        echo "| Replaced | $* |"
        echo "| Replaced by | ${VERSION} (${BUILD}) |"
        echo "| Actor | ${GITHUB_TRIGGERING_ACTOR-} |"
        echo "| Reason | ${reason//|/\\|} |"
        echo "| Record | \`${path}\` |"
    } >>"${GITHUB_STEP_SUMMARY:-/dev/null}"

    jf rt upload "$file" "$path" --flat ||
        error "removed $* from DEV but could not store the supersede record at ${path}; it is in the run summary"
}

main() {
    while [[ $# -gt 0 ]]; do
        case "$1" in
        --bundle-name)
            BUNDLE_NAME="$2"
            shift 2
            ;;
        --version)
            VERSION="$2"
            shift 2
            ;;
        --project)
            PROJECT="$2"
            shift 2
            ;;
        --reason)
            REASON="$2"
            shift 2
            ;;
        --build)
            BUILD="$2"
            shift 2
            ;;
        --log)
            LOG="$2"
            shift 2
            ;;
        --help)
            show_help
            exit 0
            ;;
        *) error "unknown argument: $1" ;;
        esac
    done

    [[ -n $BUNDLE_NAME ]] || error "--bundle-name is required"
    [[ -n $VERSION ]] || error "--version is required"
    [[ -n $PROJECT ]] || error "--project is required"
    [[ -f $LOG ]] || error "--log must be a file"
    REASON="${REASON:-Rebuild of ${VERSION}}"

    local found path bundle version replaced=()
    found=$(refusals)
    [[ -n $found ]] || error "the deploy failed, but not because a release bundle holds a path at DEV"

    # Check every refusal before removing anything.
    while read -r path bundle version; do
        [[ $bundle == "$BUNDLE_NAME" ]] ||
            error "${path} is held by release bundle ${bundle}, not ${BUNDLE_NAME}"
        [[ $version == "$VERSION" || $version == "$VERSION"-* ]] ||
            error "${path} is held by ${bundle}/${version}, which is not an earlier build of ${VERSION}"
        confirm "$path" "$version"
        [[ " ${replaced[*]} " == *" ${version} "* ]] || replaced+=("$version")
    done <<<"$found"

    for version in "${replaced[@]}"; do
        echo "Removing ${BUNDLE_NAME}/${version} from DEV" >&2
        jf release-bundle-delete-local "$BUNDLE_NAME" "$version" DEV --project="$PROJECT" --quiet --sync ||
            error "could not remove ${BUNDLE_NAME}/${version} from DEV"
    done
    record "${replaced[@]}"
    echo "Removed ${replaced[*]} from DEV, so ${VERSION} can be deployed again" >&2
}

main "$@"
