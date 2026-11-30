#!/usr/bin/env bash
# Resolve the Aerospike Server image to a reference pinned by digest.
#
# Prints image=<registry>/<repo>@<digest> and digest=<digest>, one per line,
# in the key=value form that GITHUB_OUTPUT reads.
set -euo pipefail

if [[ ${ENABLE_BASH_TRACE_MODE-} == "true" ]]; then
    set -x
fi

error() {
    echo "Error: $1" >&2
    exit 1
}

registry=""
repo=""
tag=""
digest=""

while [[ $# -gt 0 ]]; do
    case $1 in
    --registry) registry=$2 ;;
    --repo) repo=$2 ;;
    --tag) tag=$2 ;;
    --digest) digest=$2 ;;
    *) error "Unknown option: $1" ;;
    esac
    shift 2
done

[[ -n $registry && -n $repo ]] || error "--registry and --repo are required"

image="$registry/$repo"

if [[ -n $digest ]]; then
    [[ $digest =~ ^sha256:[0-9a-f]{64}$ ]] ||
        error "server-digest must be sha256: followed by 64 lowercase hex characters (got: '$digest')"
else
    digest=$(docker buildx imagetools inspect "$image:$tag" --format '{{.Manifest.Digest}}') ||
        error "could not resolve $image:$tag to a digest"
fi

echo "image=$image@$digest"
echo "digest=$digest"
