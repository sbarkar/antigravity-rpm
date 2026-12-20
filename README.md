# antigravity-rpm

[![CI](https://github.com/sbarkar/antigravity-rpm/actions/workflows/ci.yml/badge.svg)](https://github.com/sbarkar/antigravity-rpm/actions/workflows/ci.yml)

Google's official Antigravity desktop app for Linux, as a native, signed RPM for
**openSUSE Tumbleweed**, at most about two hours behind upstream.

Since Antigravity 2.0, Google ships Linux builds only as a tarball. The old
apt/rpm repositories stopped at 1.x, and the app's built-in updater only works
for AppImages, so a tarball install never updates itself. This project turns
the official tarball into an RPM on your own machine and serves it from a local
zypper repository, so updates arrive with `zypper dup` like any other package.

## Design principles

1. **Never modify Google's code.** Every file from the official tarball ships
   byte-identical, with the same file modes. `verify-payload.sh` enforces this
   before anything is published. With no patches, upstream changes have
   nothing to break.
2. **Check everything we can.** Google publishes no signatures or checksums,
   so the trust anchor is HTTPS to Google's own hosts. On top of that, only a
   download URL matching Google's exact bucket layout is accepted, the archive
   must contain only plain files under one directory (no links, no absolute or
   `..` paths, no setuid bits), and the app inside must report the version the
   URL claims. Any mismatch stops the run.
3. **Build where you install.** The RPM is built in a rootless openSUSE
   Tumbleweed container with networking off, so auto-generated dependencies
   use Tumbleweed's real package names.
4. **Stay native.** A real RPM in a signed zypper repo. No wrapper script, no
   changed defaults: the app runs as Google ships it.
5. **Distribute nothing.** This repository holds build scripts only. Built
   RPMs stay on the machine that built them.

## How it works

```mermaid
flowchart LR
    T[systemd user timer<br/>every 2 h] --> F
    subgraph host [your machine]
      F[fetch-official-tarball.sh<br/>strict URL + archive checks] -->|new version| B
      subgraph c [Tumbleweed container, no network]
        B[build-rpm.sh<br/>rpmbuild] --> V[verify-payload.sh<br/>byte-identical?]
      end
      V --> S[sign RPM + repo metadata<br/>local key]
      S --> R[(local zypper repo)]
    end
    A[(antigravity.google/download<br/>storage.googleapis.com)] --> F
    R --> Z[zypper dup]
    V -. failure .-> N[desktop notification]
```

## What the package contains

| Path | Content |
|---|---|
| `/opt/antigravity/` | The official tarball, unchanged |
| `/usr/bin/antigravity` | Symlink to the app's executable (found at build time; Google renamed it from `antigravity` to `antigravity-app` in 2.x) |
| `/usr/share/applications/antigravity-app.desktop` | Launcher, named after the app's own `desktopName` so its Wayland window maps to it; registers the `antigravity://` URL scheme used for sign-in |
| `/usr/share/icons/hicolor/512x512/apps/antigravity.png` | The app's own icon, taken from `app.asar` |

Not included: the Antigravity IDE and the `agy` CLI, which are separate
downloads.

## Install

Requirements: openSUSE Tumbleweed (x86_64) with `podman`, `gpg2` and
`python3`. The build tools live in the container.

```sh
git clone https://github.com/sbarkar/antigravity-rpm ~/code/antigravity-rpm
~/code/antigravity-rpm/install.sh
```

`install.sh` builds the first RPM, enables the timer and prints three root
commands that add the local repository and install the package:

```sh
sudo rpm --import ~/.local/share/antigravity-rpm/repo/RPM-GPG-KEY-antigravity-rpm
sudo zypper ar -f -p 90 dir:$HOME/.local/share/antigravity-rpm/repo antigravity-local
sudo zypper in antigravity
```

If you previously unpacked the tarball by hand, remove that copy and its
launcher afterwards so the menu shows only the packaged app.

## Operate

| Task | Command |
|---|---|
| Logs | `journalctl --user -u antigravity-rpm` |
| Check now | `systemctl --user start antigravity-rpm` |
| Rebuild current version | `./update.sh --force` |
| Roll back (last 3 versions kept) | `sudo zypper in --oldpackage antigravity-<version>` |
| Uninstall | `systemctl --user disable --now antigravity-rpm.timer && sudo zypper rm antigravity && sudo zypper rr antigravity-local` |

A failed run raises a desktop notification. Nothing is published until every
check has passed, so a failure only means you stay on the previous version.

## Security model

- **Upstream trust** rests on HTTPS to `antigravity.google` and
  `storage.googleapis.com`, plus the strict URL, archive and version checks
  above. Google publishes no signature to verify against; if that changes,
  this project will check it.
- **Builds** run rootless, with `--network=none`, from read-only mounts.
- **Local signing**: a dedicated key in `~/.local/share/antigravity-rpm/`
  signs the RPMs and `repomd.xml`. It has no passphrase so the timer can run
  unattended. It is trusted only for this one repository, on a single-user
  workstation.
- **Chromium sandbox**: `chrome-sandbox` keeps the mode Google ships (not
  setuid). Tumbleweed allows unprivileged user namespaces, so Chromium uses
  its namespace sandbox.
- **Root** is needed only for the one-time `zypper` setup and for installs.
  The automation itself never runs as root.

## CI

On every push and weekly, GitHub Actions run ShellCheck and a full build
against the newest official release in a Tumbleweed container: fetch and check,
build, payload-identity check, and a `zypper --dry-run` install to prove that
dependencies resolve on current Tumbleweed. CI publishes no artifacts.

## Layout

```
install.sh                         one-time setup
update.sh                          check, build, verify, sign, publish (run by the timer)
scripts/fetch-official-tarball.sh  checked download from Google's download page
scripts/build-rpm.sh               tarball -> RPM (inside the container)
scripts/verify-payload.sh          official files must be byte-identical
packaging/antigravity.spec
packaging/antigravity-app.desktop
container/Containerfile            Tumbleweed builder, rebuilt weekly or on change
systemd/                           user service + timer
```

## Related projects

[Fr1eran/antigravity-rpm](https://github.com/Fr1eran/antigravity-rpm) packages
the app and the IDE for Fedora via COPR. Its dependencies use Fedora package
names, so it does not install on openSUSE.

## Limitations

- x86_64 only. Tested on Tumbleweed; Leap and other RPM distributions are untested.
- The version is read from Google's download page. If Google changes the page
  or the bucket layout, the run fails loudly (notification, red CI) rather
  than guessing.

## License and disclaimer

The scripts in this repository are MIT-licensed. Antigravity is Google's
proprietary software, covered by Google's terms. This repository contains and
distributes none of it.

Not affiliated with or endorsed by Google. "Antigravity" and "Google" are
trademarks of Google LLC.
