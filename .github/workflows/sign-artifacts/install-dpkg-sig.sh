#!/usr/bin/env bash
# dpkg-sig is not in the Ubuntu 24.04 archive. Do not replace this with `apt-get install dpkg-sig`.
set -euo pipefail

DPKG_SIG_VERSION="0.13.1+nmu4"
DPKG_SIG_SHA256="c6eb0f053b7e67695b342720ddbe1126e6b0939e1520ace1fa7e0097426c73d1"
DPKG_SIG_URL="https://launchpad.net/ubuntu/+archive/primary/+files/dpkg-sig_${DPKG_SIG_VERSION}_all.deb"

if [[ "$(dpkg-query -W -f='${Version}' dpkg-sig 2>/dev/null || true)" == "$DPKG_SIG_VERSION" ]]; then
    echo "dpkg-sig $DPKG_SIG_VERSION is already installed"
    exit 0
fi

SUDO=""
if [[ $EUID -ne 0 ]]; then
    SUDO="sudo"
fi

workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT
deb="$workdir/dpkg-sig_${DPKG_SIG_VERSION}_all.deb"

curl -fsSL --retry 3 -o "$deb" "$DPKG_SIG_URL"
echo "$DPKG_SIG_SHA256  $deb" | sha256sum -c -

$SUDO apt-get update -qq
$SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "$deb"

installed=$(dpkg-query -W -f='${Version}' dpkg-sig)
if [[ $installed != "$DPKG_SIG_VERSION" ]]; then
    echo "ERROR: expected dpkg-sig $DPKG_SIG_VERSION, found $installed" >&2
    exit 1
fi
command -v dpkg-sig
echo "Installed dpkg-sig $installed"
