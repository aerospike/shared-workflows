#!/usr/bin/env bash
set -euo pipefail

GO_PROXY_URL="${GO_PROXY_URL:-https://proxy.golang.org}"
FIELDS=(description apiDocumentation artifacts)

usage() {
    cat <<EOF
Usage: $(basename "$0") --file PATH --product FULL_NAME [--version VERSION]

Sets the Go module major version (/vN) in the description, apiDocumentation and artifacts
fields of one product stanza in download.config.js.

  --file      Path to download.config.js
  --product   Value of the stanza's fullName field, for example "Aerospike Go Client Library"
  --version   Released version, for example v9.0.0 or 9.0.0. Its major version is set when it
              is newer than the major version in the file. Empty selects the newest major
              version that has a MAJOR.MINOR.PATCH release in the Go module proxy.

The module path and current major version are read from the stanza's apiDocumentation URL
(https://pkg.go.dev/<module>/vN).

Writes download-path, module, previous-major, major and changed to \$GITHUB_OUTPUT when it is set.
EOF
}

error() {
    echo "::error::$*" >&2
    exit 1
}

# On a connection error curl prints 000 and exits non-zero; without || true, set -e exits before the status check.
proxy_get() {
    curl -sS --retry 3 -o "$2" -w '%{http_code}' "${GO_PROXY_URL}/$1" || true
}

main() {
    local file="" product="" version=""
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

    local range start end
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

    # Prettier moves a long value to the line after its key.
    local -A value_line=()
    local key line
    while read -r key line; do
        [[ -z ${value_line[$key]-} ]] || error "Field ${key} appears more than once in the \"${product}\" stanza"
        value_line[$key]="$line"
    done < <(
        awk -v start="$start" -v end="$end" '
        NR < start || NR > end { next }
        pending != "" { print pending, NR; pending = ""; next }
        /^[[:space:]]*(description|apiDocumentation|artifacts):/ {
            k = $0
            sub(/^[[:space:]]*/, "", k)
            sub(/:.*/, "", k)
            if ($0 ~ /:[[:space:]]*["'\''`]/) print k, NR
            else pending = k
        }' "$file"
    )
    for key in "${FIELDS[@]}"; do
        [[ -n ${value_line[$key]-} ]] || error "No ${key} field in the \"${product}\" stanza"
    done

    local api_doc module current
    api_doc="$(sed -n "${value_line[apiDocumentation]}p" "$file")"
    [[ $api_doc =~ pkg\.go\.dev/([A-Za-z0-9._~/-]+)/v([0-9]+)([\"?]|$) ]] ||
        error "apiDocumentation of \"${product}\" is not a https://pkg.go.dev/<module>/vN URL"
    module="${BASH_REMATCH[1]}"
    current="${BASH_REMATCH[2]}"

    local software param
    software="$(awk -v start="$start" '
        NR >= start { exit }
        /^[[:space:]]*software:[[:space:]]*"/ { v = $0; sub(/^[^"]*"/, "", v); sub(/".*/, "", v) }
        END { print v }' "$file")"
    param="$(sed -n "${start},${end}p" "$file" | sed -n -E 's/^[[:space:]]*param:[[:space:]]*"([^"]*)".*/\1/p' | head -n1)"
    [[ -n $software && -n $param ]] || error "No software or param value found for \"${product}\""

    local module_re="${module//./\\.}/v${current}([^0-9]|$)"
    for key in "${FIELDS[@]}"; do
        grep -qE "$module_re" <<<"$(sed -n "${value_line[$key]}p" "$file")" ||
            error "${key} of \"${product}\" does not reference ${module}/v${current}"
    done
    [[ "$(sed -n "${start},${end}p" "$file" | grep -cE "$module_re")" -eq ${#FIELDS[@]} ]] ||
        error "Lines other than ${FIELDS[*]} in the \"${product}\" stanza reference ${module}/v${current}"

    local target="$current" response="${RUNNER_TEMP:-/tmp}/go-proxy-response.json" status
    if [[ -n $version ]]; then
        [[ $version =~ ^v?([0-9]+)\.[0-9]+\.[0-9]+$ ]] ||
            error "Version \"${version}\" is not MAJOR.MINOR.PATCH"
        local released="${BASH_REMATCH[1]}"
        if [[ $released -gt $current ]]; then
            status="$(proxy_get "${module}/v${released}/@v/v${version#v}.info" "$response")"
            [[ $status == 200 ]] ||
                error "${module}/v${released}@v${version#v} not found in ${GO_PROXY_URL} (HTTP ${status})"
            target="$released"
        fi
    else
        local next latest
        while :; do
            next=$((target + 1))
            status="$(proxy_get "${module}/v${next}/@latest" "$response")"
            case "$status" in
            200) ;;
            404 | 410) break ;;
            *) error "Could not query ${module}/v${next} in ${GO_PROXY_URL} (HTTP ${status})" ;;
            esac
            latest="$(jq -r '.Version // ""' "$response")"
            [[ $latest =~ ^v${next}\.[0-9]+\.[0-9]+$ ]] || break
            target="$next"
        done
    fi

    local changed=false
    if [[ $target -gt $current ]]; then
        local esc_module="${module//./\\.}"
        for key in "${FIELDS[@]}"; do
            sed -i -E "${value_line[$key]}s#${esc_module}/v${current}([^0-9]|\$)#${module}/v${target}\\1#g" "$file"
        done
        [[ "$(sed -n "${start},${end}p" "$file" | grep -cE "${module//./\\.}/v${target}([^0-9]|$)")" -eq ${#FIELDS[@]} ]] ||
            error "Not every field was updated to ${module}/v${target}"
        echo "\"${product}\": v${current} -> v${target}"
        changed=true
    else
        echo "\"${product}\" is at v${current}; no newer major version found"
    fi

    if [[ -n ${GITHUB_OUTPUT-} ]]; then
        {
            echo "download-path=/download/${software}/${param}/"
            echo "module=${module}"
            echo "previous-major=${current}"
            echo "major=${target}"
            echo "changed=${changed}"
        } >>"$GITHUB_OUTPUT"
    fi
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
