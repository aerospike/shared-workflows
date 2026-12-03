#!/usr/bin/env bash
# Usage: verify-deb-signatures.sh <dir>
# Needs dpkg-sig (install-dpkg-sig.sh) and the signing public key in the gpg keyring.
set -euo pipefail

dir=${1:?usage: verify-deb-signatures.sh <dir>}

mapfile -t debs < <(find "$dir" -type f -name '*.deb' | sort)
if [[ ${#debs[@]} -eq 0 ]]; then
    echo "::error::no .deb files under ${dir}"
    exit 1
fi

failed=0
for deb in "${debs[@]}"; do
    ok=true
    members=$(ar t "$deb")
    if ! grep -qx '_gpgbuilder' <<<"$members"; then
        echo "::error::${deb} has no _gpgbuilder member"
        ok=false
    else
        verify_out=$(dpkg-sig --verify "$deb" 2>&1 || true)
        if ! grep -q '^GOODSIG _gpgbuilder' <<<"$verify_out"; then
            echo "::error::dpkg-sig --verify does not report GOODSIG for ${deb}: ${verify_out//$'\n'/ }"
            ok=false
        fi
    fi
    if ! gpg --batch --verify "${deb}.asc" "$deb" 2>/dev/null; then
        echo "::error::${deb}.asc does not verify against ${deb}"
        ok=false
    fi
    if [[ $ok == true ]]; then
        echo "verified ${deb}"
    else
        failed=$((failed + 1))
    fi
done

if [[ $failed -gt 0 ]]; then
    echo "::error::${failed} of ${#debs[@]} .deb files failed signature checks"
    exit 1
fi
echo "All ${#debs[@]} .deb files have a verified _gpgbuilder signature and .asc"
