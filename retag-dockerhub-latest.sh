#!/usr/bin/env bash
# Copy existing Docker Hub tags onto extra names, preserving the multi-arch
# manifest. Actions login uses AEROSPIKE_DOCKER_ORG_NAME /
# AEROSPIKE_DOCKER_ORG_RW_TOKEN, the same Hub org token as asadm/aql.
set -euo pipefail

USERNAME="${DOCKERHUB_USERNAME:-aerospike}"
DRY_RUN="false"
SKIP_LOGIN="false"
DISPATCH="false"
DOCKER_MODE="false"
REPO="${GH_REPO:-aerospike/shared-workflows}"
WORKFLOW="example_retag-dockerhub-latest.yaml"

# source_image dest_tag [dest_tag...]
RETAGS=(
    'aerospike/aerospike-graph-service:3.3.3_20261021T003420Z 3.3.3 latest'
    'aerospike/aerospike-graph-service:3.3.3-slim_20261021T003142Z 3.3.3-slim latest-slim'
)

error() {
    echo "Error: $*" >&2
    exit 1
}

show_help() {
    cat <<EOF
Usage: $0 [OPTIONS]

Copy each source tag onto the listed dest tags with docker buildx imagetools.
That keeps both amd64 and arm64; a local docker tag + push would not.

Default on a Mac: dispatch ${WORKFLOW} on ${REPO}, which logs in with
the Hub org token (AEROSPIKE_DOCKER_ORG_RW_TOKEN).

Options:
  --dry-run       Print docker commands / dispatch with dry-run=true
  --dispatch      Force GitHub Actions dispatch (default on a laptop)
  --docker        Run docker commands on this machine (needs a token)
  --skip-login    Do not docker login (used by the Actions workflow)
  --help, -h      Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
    --dry-run)
        DRY_RUN="true"
        shift
        ;;
    --dispatch)
        DISPATCH="true"
        shift
        ;;
    --docker)
        DOCKER_MODE="true"
        shift
        ;;
    --skip-login)
        SKIP_LOGIN="true"
        shift
        ;;
    --help | -h)
        show_help
        exit 0
        ;;
    *)
        error "Unknown argument: $1"
        ;;
    esac
done

if [[ $DISPATCH == true && $DOCKER_MODE == true ]]; then
    error "Cannot combine --dispatch and --docker"
fi

run() {
    if [[ $DRY_RUN == true ]]; then
        printf '[dry-run]'
        printf ' %q' "$@"
        printf '\n'
        return 0
    fi
    "$@"
}

current_ref() {
    if [[ -n ${GH_REF-} ]]; then
        printf '%s\n' "$GH_REF"
        return
    fi
    git rev-parse --abbrev-ref HEAD 2>/dev/null || printf 'main\n'
}

dispatch_workflow() {
    command -v gh >/dev/null 2>&1 || error "gh is not installed or not on PATH"
    gh auth status >/dev/null 2>&1 || error "gh is not logged in; run: gh auth login"

    local ref
    ref="$(current_ref)"
    local dry_input=false
    if [[ $DRY_RUN == true ]]; then
        dry_input=true
    fi

    echo "Dispatching ${WORKFLOW} on ${REPO}@${ref} (dry-run=${dry_input})"
    echo "This run uses AEROSPIKE_DOCKER_ORG_NAME / AEROSPIKE_DOCKER_ORG_RW_TOKEN."

    local before=""
    before="$(gh run list --repo "$REPO" --workflow "$WORKFLOW" --branch "$ref" --limit 1 --json databaseId --jq '.[0].databaseId // empty' 2>/dev/null || true)"

    gh workflow run "$WORKFLOW" --repo "$REPO" --ref "$ref" -f "dry-run=${dry_input}"

    echo "Waiting for the workflow run to appear..."
    local rid=""
    local i
    for i in $(seq 1 30); do
        rid="$(gh run list --repo "$REPO" --workflow "$WORKFLOW" --branch "$ref" --limit 1 --json databaseId --jq '.[0].databaseId // empty')"
        if [[ -n $rid && $rid != "$before" ]]; then
            break
        fi
        rid=""
        sleep 2
    done

    [[ -n $rid ]] || error "Timed out waiting for workflow run on ${REPO}@${ref}. Push ${WORKFLOW} to that ref first."

    echo "Watching run ${rid}"
    gh run watch "$rid" --repo "$REPO" --exit-status
    echo "https://github.com/${REPO}/actions/runs/${rid}"
}

retag_with_docker() {
    command -v docker >/dev/null 2>&1 || error "docker is not installed or not on PATH"
    docker buildx imagetools --help >/dev/null 2>&1 || error "docker buildx imagetools is required to copy multi-arch tags"

    if [[ $SKIP_LOGIN != true && $DRY_RUN != true ]]; then
        if [[ -n ${DOCKERHUB_TOKEN-} ]]; then
            printf '%s\n' "$DOCKERHUB_TOKEN" | docker login --username "$USERNAME" --password-stdin
        else
            echo "Logging in to Docker Hub as ${USERNAME} (password/token will not be echoed)"
            docker login --username "$USERNAME"
        fi
    elif [[ $DRY_RUN == true && $SKIP_LOGIN != true ]]; then
        echo "[dry-run] would docker login --username ${USERNAME}"
    fi

    local entry src repo dest
    local -a create_args
    for entry in "${RETAGS[@]}"; do
        # shellcheck disable=SC2086
        set -- $entry
        src="$1"
        shift
        repo="${src%:*}"
        create_args=(docker buildx imagetools create)
        echo "==> $src"
        for dest in "$@"; do
            create_args+=(--tag "${repo}:${dest}")
            echo "    -> ${repo}:${dest}"
        done
        create_args+=("$src")
        run "${create_args[@]}"
    done

    echo "Done. Copied ${#RETAGS[@]} source tags."
}

if [[ $DOCKER_MODE == true || $SKIP_LOGIN == true || -n ${GITHUB_ACTIONS-} ]]; then
    retag_with_docker
else
    dispatch_workflow
fi
