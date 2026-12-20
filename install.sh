#!/bin/bash
# One-time setup: build the first RPM, install the systemd user timer and
# print the root commands that add the local repository to zypper.
set -euo pipefail

SRC=$(cd "$(dirname "$0")" && pwd)
STATE=${XDG_DATA_HOME:-$HOME/.local/share}/antigravity-rpm
UNITS=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user

for cmd in podman gpg rpmsign curl python3 gdbus flock; do
  command -v "$cmd" >/dev/null || { echo "missing: $cmd" >&2; exit 1; }
done

mkdir -p "$UNITS"
rm -f "$UNITS/antigravity-rpm.service" "$UNITS/antigravity-rpm.timer"  # replace old copies or links
sed "s|@REPO_DIR@|$SRC|" "$SRC/systemd/antigravity-rpm.service.in" > "$UNITS/antigravity-rpm.service"
install -m0644 "$SRC/systemd/antigravity-rpm.timer" "$UNITS/"
systemctl --user daemon-reload

"$SRC/update.sh"
systemctl --user enable --now antigravity-rpm.timer

cat <<EOF

Local repository ready: $STATE/repo
Add it to zypper and install (once, as root):

  sudo rpm --import $STATE/repo/RPM-GPG-KEY-antigravity-rpm
  sudo zypper ar -f -p 90 dir:$STATE/repo antigravity-local
  sudo zypper in antigravity

Updates then arrive with your normal 'zypper dup' / 'zypper up'.
EOF
