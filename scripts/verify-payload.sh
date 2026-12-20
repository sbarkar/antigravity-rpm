#!/bin/bash
# Prove the RPM ships Google's tarball unchanged: every file under
# /opt/antigravity must match the tarball byte for byte and mode for mode,
# with nothing added and nothing missing.
#
# Usage: verify-payload.sh <tarball> <rpm>
set -euo pipefail

tarball=$(realpath "$1") rpm=$(realpath "$2")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir "$work/tar" "$work/rpm"
tar -xzf "$tarball" -C "$work/tar" --strip-components=1 --no-same-owner
(cd "$work/rpm" && rpm2cpio "$rpm" | cpio -idm --quiet --no-absolute-filenames)

# One line per file: mode (permission bits only), sha256, relative path.
manifest() {
  (cd "$1" && find . -type f -printf '%m %p\n' | sort -k2 | while read -r mode path; do
    printf '%s %s %s\n' "$mode" "$(sha256sum "$path" | cut -d' ' -f1)" "$path"
  done)
}
manifest "$work/tar" > "$work/want"
manifest "$work/rpm/opt/antigravity" > "$work/have"

if ! diff -u "$work/want" "$work/have" > "$work/diff"; then
  echo "payload differs from the official tarball:" >&2
  head -40 "$work/diff" >&2
  exit 1
fi

# Outside /opt/antigravity only the launcher link, desktop entry and icon.
extra=$(cd "$work/rpm" && find . \( -type f -o -type l \) ! -path './opt/antigravity/*' | sort)
expected=$'./usr/bin/antigravity\n./usr/share/applications/antigravity-app.desktop\n./usr/share/icons/hicolor/512x512/apps/antigravity.png'
if [ "$extra" != "$expected" ]; then
  echo "unexpected files outside /opt/antigravity:" >&2
  echo "$extra" >&2
  exit 1
fi

echo "payload verified: $(wc -l < "$work/want") files identical to the official tarball"
