#!/bin/bash
# Find the current Antigravity release on Google's official download page and
# download its Linux x86_64 tarball, with strict checks on everything we accept.
#
# Usage: fetch-official-tarball.sh <outdir>                  download and check
#        fetch-official-tarball.sh --version-only            print the version
#
# Writes <outdir>/Antigravity.tar.gz plus VERSION, BUILD_ID and SOURCE_URL.
#
# Trust: Google publishes no signatures or checksums for these tarballs, so the
# trust anchor is HTTPS to Google's own hosts. We only accept a download URL
# that matches Google's exact bucket layout, and we check that the archive is
# well-formed and that the app inside reports the version the URL claims.
set -euo pipefail

PAGE=https://antigravity.google/download
URL_RE='^https://storage\.googleapis\.com/antigravity-public/antigravity-hub/([0-9]+\.[0-9]+\.[0-9]+)-([0-9]+)/linux-x64/Antigravity\.tar\.gz$'
CURL=(curl --proto "=https" --tlsv1.2 -fsSL --retry 3 --connect-timeout 20)

die() { echo "fetch-official-tarball: $*" >&2; exit 1; }

# The page links one tarball per platform; it must be exactly one for linux-x64.
resolve_url() {
  local urls n
  urls=$("${CURL[@]}" "$PAGE" \
    | grep -oE 'https://storage\.googleapis\.com/antigravity-public/antigravity-hub/[^"<> ]+' \
    | grep -E "$URL_RE" | sort -u) || true
  n=$(printf '%s' "$urls" | grep -c . || true)
  [ "$n" -eq 1 ] || die "expected 1 linux-x64 tarball link on $PAGE, found $n"
  printf '%s\n' "$urls"
}

url=$(resolve_url)
[[ $url =~ $URL_RE ]] || die "unexpected URL: $url"
version=${BASH_REMATCH[1]} build_id=${BASH_REMATCH[2]}

if [ "${1:-}" = --version-only ]; then
  echo "$version"
  exit 0
fi

out=${1:?usage: fetch-official-tarball.sh <outdir> | --version-only}
mkdir -p "$out"
"${CURL[@]}" --max-time 900 -o "$out/Antigravity.tar.gz.part" "$url"
mv "$out/Antigravity.tar.gz.part" "$out/Antigravity.tar.gz"

# Archive must be one top-level directory of plain files and directories:
# no links, devices, absolute or parent paths, and no setuid/setgid bits.
# The app's own package.json must report the version from the URL.
python3 -I - "$out/Antigravity.tar.gz" "$version" <<'EOF'
import json, struct, sys, tarfile

path, want = sys.argv[1], sys.argv[2]
top = None
asar = None
with tarfile.open(path, "r:gz") as tf:
    for m in tf:
        name = m.name.rstrip("/")
        parts = name.split("/")
        if name.startswith("/") or ".." in parts or not name:
            sys.exit(f"unsafe path: {m.name}")
        if not (m.isfile() or m.isdir()):
            sys.exit(f"not a plain file or directory: {m.name}")
        if m.mode & 0o6000:
            sys.exit(f"setuid/setgid bit: {m.name}")
        if top is None:
            top = parts[0]
        elif parts[0] != top:
            sys.exit(f"more than one top-level directory: {top}, {parts[0]}")
        if name == f"{top}/resources/app.asar":
            asar = tf.extractfile(m).read()
if asar is None:
    sys.exit("resources/app.asar missing")

# asar: pickle header (uint32 size, uint32 header size, uint32, uint32 json len), then JSON
json_len = struct.unpack_from("<I", asar, 12)[0]
header = json.loads(asar[16:16 + json_len])
base = 8 + struct.unpack_from("<I", asar, 4)[0]
pj = header["files"]["package.json"]
pkg = json.loads(asar[base + int(pj["offset"]):base + int(pj["offset"]) + pj["size"]])
if pkg.get("version") != want:
    sys.exit(f"app reports version {pkg.get('version')}, URL says {want}")
print(f"archive ok: top-level {top}/, app version {want}")
EOF

echo "$version" > "$out/VERSION"
echo "$build_id" > "$out/BUILD_ID"
echo "$url" > "$out/SOURCE_URL"
echo "Antigravity $version (build $build_id)"
echo "source: $url"
echo "sha256: $(sha256sum "$out/Antigravity.tar.gz" | cut -d' ' -f1)"
