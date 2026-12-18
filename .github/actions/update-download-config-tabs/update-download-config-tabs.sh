#!/usr/bin/env bash
set -euo pipefail

JFROG_URL="${JFROG_URL:-https://aerospike.jfrog.io/artifactory}"
SEMVER_RE='^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$'

usage() {
    cat <<EOF
Usage: $(basename "$0") --file PATH --product FULL_NAME [--version VERSION | --jf-repo REPO]

Sets the version on every code: line of one product stanza in download.config.js.

  --file      Path to download.config.js
  --product   Value of the stanza's fullName field, for example "Aerospike Java SDK"
  --version   Version to set
  --jf-repo   JFrog repository to read the newest release from when --version is empty,
              for example clients-maven-prod-public-local. The artifact comes from the
              stanza's <groupId> and <artifactId> elements. Snapshot and pre-release
              folders are skipped.

Writes previous-version, version and changed to \$GITHUB_OUTPUT when it is set.
EOF
}

error() {
    echo "::error::$*" >&2
    exit 1
}

# sort -V orders 1.2.0 before 1.2.0-rc.1, so the pre-release suffix is compared separately.
version_gt() {
    local a="$1" b="$2" base_a base_b pre_a="" pre_b=""
    base_a="${a%%-*}"
    base_b="${b%%-*}"
    [[ $a == *-* ]] && pre_a="${a#*-}"
    [[ $b == *-* ]] && pre_b="${b#*-}"
    if [[ $base_a != "$base_b" ]]; then
        [[ "$(printf '%s\n%s\n' "$base_a" "$base_b" | sort -V | tail -n1)" == "$base_a" ]]
        return
    fi
    [[ -z $pre_a && -n $pre_b ]] && return 0
    [[ -z $pre_a || -z $pre_b || $pre_a == "$pre_b" ]] && return 1
    [[ "$(printf '%s\n%s\n' "$pre_a" "$pre_b" | sort -V | tail -n1)" == "$pre_a" ]]
}

main() {
    local file="" product="" version="" jf_repo=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
        --file)
            file="$2"
            shift 2
            ;;
        --product)
            product="$2"
            shift 2
            ;;
        --version)
            version="$2"
            shift 2
            ;;
        --jf-repo)
            jf_repo="$2"
            shift 2
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            usage >&2
            error "Unknown argument: $1"
            ;;
        esac
    done
    [[ -f $file ]] || error "File not found: ${file}"
    [[ -n $product ]] || error "--product is required"

    local range start end stanza
    # Commented-out stanzas start with //, so a plain fullName search also matches them.
    range="$(
        awk -v name="$product" '
        /^[[:space:]]*fullName:[[:space:]]*"/ {
            if (start && !end) end = NR - 1
            v = $0
            sub(/^[[:space:]]*fullName:[[:space:]]*"/, "", v)
            sub(/",?[[:space:]]*$/, "", v)
            if (v == name) { count++; start = NR; end = 0 }
        }
        END {
            if (count != 1) exit 1
            if (!end) end = NR
            print start, end
        }' "$file"
    )" ||
        error "Expected exactly one uncommented stanza with fullName \"${product}\""
    read -r start end <<<"$range"
    stanza="$(sed -n "${start},${end}p" "$file")"

    local group artifact current code_lines
    group="$(grep -o '<groupId>[^<]*</groupId>' <<<"$stanza" | head -n1 | sed 's/<[^>]*>//g')"
    artifact="$(grep -o '<artifactId>[^<]*</artifactId>' <<<"$stanza" | head -n1 | sed 's/<[^>]*>//g')"
    current="$(grep -o '<version>[^<]*</version>' <<<"$stanza" | head -n1 | sed 's/<[^>]*>//g')"
    [[ -n $group && -n $artifact && -n $current ]] ||
        error "No <groupId>, <artifactId> and <version> elements found in the \"${product}\" stanza"
    [[ $current =~ $SEMVER_RE ]] || error "Current version \"${current}\" is not a semantic version"

    code_lines="$(grep -cE '^[[:space:]]*code:' <<<"$stanza" || true)"
    [[ $code_lines -gt 0 ]] || error "No code: lines in the \"${product}\" stanza"
    [[ "$(grep -E '^[[:space:]]*code:' <<<"$stanza" | grep -cF "$current")" -eq $code_lines ]] ||
        error "Not every code: line in the \"${product}\" stanza contains ${current}"

    if [[ -z $version ]]; then
        [[ -n $jf_repo ]] || error "--version or --jf-repo is required"
        local folder="${jf_repo}/${group//.//}/${artifact}" listing
        listing="$(curl -fsSL --retry 3 "${JFROG_URL}/api/storage/${folder}")" ||
            error "Could not list ${folder} in JFrog"
        version="$(jq -r '.children[] | select(.folder) | .uri | ltrimstr("/")' <<<"$listing" |
            { grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' || true; } | sort -V | tail -n1)"
        [[ -n $version ]] || error "No release of ${group}:${artifact} found in ${jf_repo}"
    fi
    [[ $version =~ $SEMVER_RE ]] || error "Version \"${version}\" is not a semantic version"

    local changed=false
    if [[ $version == "$current" ]]; then
        echo "\"${product}\" is already at ${version}"
    elif version_gt "$version" "$current"; then
        local esc_current="${current//./\\.}"
        sed -i -E "${start},${end}{
            /^[[:space:]]*code:/s/(^|[^0-9.])${esc_current}([^0-9A-Za-z.-]|$)/\\1${version}\\2/g
        }" "$file"
        stanza="$(sed -n "${start},${end}p" "$file")"
        [[ "$(grep -E '^[[:space:]]*code:' <<<"$stanza" | grep -cF "$version")" -eq $code_lines ]] ||
            error "Not every code: line was updated to ${version}"
        echo "\"${product}\": ${current} -> ${version}"
        changed=true
    else
        error "Version ${version} is older than the current version ${current} of \"${product}\""
    fi

    if [[ -n ${GITHUB_OUTPUT-} ]]; then
        {
            echo "previous-version=${current}"
            echo "version=${version}"
            echo "changed=${changed}"
        } >>"$GITHUB_OUTPUT"
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
