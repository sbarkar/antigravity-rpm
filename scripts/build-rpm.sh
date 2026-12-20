#!/bin/bash
# Build the RPM from a checked official tarball. Runs on openSUSE Tumbleweed
# (the builder container, or CI) so auto-generated dependencies use
# Tumbleweed package names.
#
# Usage: build-rpm.sh <tarball> <version> <outdir>
set -euo pipefail

tarball=$(realpath "$1") version=$2 out=$(realpath "$3")
here=$(cd "$(dirname "$0")" && pwd)
spec=$here/../packaging/antigravity.spec
extras=$here/../packaging

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

mkdir payload
tar -xzf "$tarball" -C payload --strip-components=1 --no-same-owner

# Google renamed the main executable between releases (antigravity ->
# antigravity-app), so find it instead of assuming: the one top-level
# executable that is not Electron's sandbox or crash handler and not a library.
mapfile -t exes < <(find payload -maxdepth 1 -type f -perm -u+x \
  ! -name chrome-sandbox ! -name chrome_crashpad_handler ! -name '*.so' ! -name '*.so.*' \
  -printf '%f\n')
[ "${#exes[@]}" -eq 1 ] || { echo "expected one main executable, found: ${exes[*]:-none}" >&2; exit 1; }

# The app's own 512x512 icon lives inside app.asar (not unpacked).
python3 -I - payload/resources/app.asar "$work/antigravity.png" <<'EOF'
import json, struct, sys
data = open(sys.argv[1], "rb").read()
json_len = struct.unpack_from("<I", data, 12)[0]
header = json.loads(data[16:16 + json_len])
base = 8 + struct.unpack_from("<I", data, 4)[0]
entry = header["files"]["icon.png"]
png = data[base + int(entry["offset"]):base + int(entry["offset"]) + entry["size"]]
if png[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", png[16:24]) != (512, 512):
    sys.exit("icon.png in app.asar is not a 512x512 PNG")
open(sys.argv[2], "wb").write(png)
EOF

rpmbuild -bb "$spec" \
  --define "_topdir $work/rpmbuild" \
  --define "upstream_version $version" \
  --define "payload $work/payload" \
  --define "main_exe ${exes[0]}" \
  --define "icon $work/antigravity.png" \
  --define "extras $extras" \
  --quiet

install -m0644 "$work"/rpmbuild/RPMS/x86_64/antigravity-"$version"-*.x86_64.rpm "$out"/
