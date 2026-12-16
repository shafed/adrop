# adrop

Moves files and clipboard text between your own devices over a key-pinned TLS
connection.

This repository implements the **PC side** (Arch Linux) from
[`SPEC.md`](SPEC.md): a single Go binary that is the **desktop app**, the
resident **daemon** and a thin **CLI**. Running `adrop` with no arguments opens
the drag-drop window; the CLI lives under explicit subcommands.

The phone app lives in `app/` (Flutter, with the Go core from `core/`). Because the daemon is symmetric — it both
serves and originates transfers — two PCs can pair and exchange files directly,
which is also how the protocol is integration-tested.

**Where this is going:** discovery of every adrop device on the LAN with
tap-to-pair, transfers between paired devices outside a shared network (no own
server: public Reticulum hubs to meet, then a direct ICE/QUIC channel), one Go
core for all platforms with a Flutter UI on Linux and Android, Windows later.
The target is described in [`SPEC.md`](SPEC.md), the order of work in
[`PLAN.md`](PLAN.md). This README describes what exists today.

## Features (MVP)

- **Pairing via QR.** `adrop pair show` prints a scannable QR (and the raw
  `adrop://pair?d=...` URI). The QR carries the device name, its self-signed
  certificate + fingerprint, and a LAN address. The scanning peer pins the
  fingerprint; a back-connect lets both sides pin each other.
- **Pinned mutual TLS.** Every connection is TLS 1.3 with both sides presenting
  certificates; a peer is accepted only if its certificate fingerprint is in the
  trusted set. No CA, no passwords, MITM-resistant. Revocation is immediate.
- **Multi-file, single-session transfer.** `adrop send <peer> a.pdf b.jpg` sends
  all files in one session; each file's SHA-256 is verified by the receiver,
  which discards mismatches.
- **Folder transfer.** Send a folder recursively, including empty directories, with
  `adrop send <peer> /path/to/folder`. Both devices must support folder transfers.
  On Android use **Pick Folder** to send; received folders land in Downloads
  (Android 10+). Folder paths remain intact, including offline
  queued sends. Symbolic links and special files are rejected.
- **Safe receive.** Files land in `~/Downloads`; name collisions auto-rename
  (`file.pdf` → `file (1).pdf`). Never overwrites, never prompts.
- **Clipboard push.** `adrop clip <peer>` pushes the local Wayland clipboard
  (via `wl-paste`) to a peer, which silently sets it (via `wl-copy`).
- **Desktop notifications** via `notify-send` on receive.
- **Unix-socket IPC** between CLI and daemon; **systemd user service** for the
  daemon.

## Build & install

```sh
make build              # produces ./adrop (CLI + daemon), static, CGO_ENABLED=0
make test               # unit + integration tests
make race               # tests under the race detector
make install            # ~/.local/bin/adrop and adrop-daemon + the systemd unit
make app-install        # the window (Flutter, app/): adrop-gui, icon, app menu
systemctl --user daemon-reload
systemctl --user enable --now adrop
```

`make install` puts the one binary under two names: `adrop` for the CLI and
`adrop-daemon`, which the systemd unit runs (`ExecStart=…/adrop-daemon daemon`).

The window and the phone app are one Flutter app in `app/` (needs the
Flutter SDK; `FLUTTER=/path/to/flutter make …`). On the PC it is a client of
the daemon over its socket, like the CLI. The phone app embeds the Go core
(`core/`, built by `make core-android`, which needs gomobile and the Android
NDK) and runs it in a foreground service:

```sh
make app-linux          # app/build/linux/x64/release/bundle/adrop-gui
make app-android        # app/build/app/outputs/flutter-apk/app-release.apk
```

The phone app installs as `com.adrop`. The previous Kotlin app had the same
id but another signing key: remove it before installing this one.

Runtime dependencies: `wl-clipboard` (`wl-copy`/`wl-paste`) for clipboard,
`libnotify` (`notify-send`) for notifications. Neither is required for file
transfer.

### FCM wake relay (optional)

When a direct dial to the phone fails, the daemon asks a local relay to send an
FCM push so the phone opens its receive window, then retries. The relay is
opt-in because it needs a Firebase service-account key:

```sh
make relay-install      # builds adrop-relay, installs the binary + user unit
cp <service-account>.json ~/.config/adrop/fcm-service-account.json
systemctl --user daemon-reload
systemctl --user enable --now adrop-relay
```

The relay listens on **127.0.0.1:18080** only — `/wake` is unauthenticated and
pushes to whatever FCM token it is given, so it must not be reachable from the
LAN. The daemon finds it via `ADROP_RELAY` (set to `http://localhost:18080` in
the packaged unit).

`adrop.service` declares `Wants=adrop-relay.service`, so the relay comes up with
the daemon once it is enabled. The dependency is deliberately weak: with no
relay installed the daemon still starts and simply has no wake fallback. The
relay unit carries `ConditionPathExists=` on the key, so a missing key makes
systemd skip it instead of crash-looping.

**If wake stops working,** check the relay first — `systemctl --user status
adrop-relay`. A stopped relay shows up in the daemon's journal as
`FCM wake failed: Post "http://localhost:18080/wake": … connection refused`.

### The window

One column, the same as the phone: the paired devices to send to, nearby
adrop devices to pair with, files (choose, drop onto the window, or Ctrl+V a
copied path), the clipboard, and what came in. If the daemon isn't running,
the window says so and offers **Start daemon**. The QR button pairs by QR, the
devices button renames and revokes, Esc goes back. A bare `adrop` opens it. A send to an
unreachable paired device waits in the outbox and retries on discovery or
network changes. **Cancel sending** stops an active or queued send; files
the other device already acknowledged stay there.

### Windows

`adrop-windows-setup.exe` installs for the current user, without
administrator rights, into `%LOCALAPPDATA%\Programs\adrop`: `adrop.exe` (CLI),
`adrop-daemon.exe` (the daemon, no console window) and the window
(`adrop-gui.exe`). It starts the daemon at login (`HKCU\…\Run`, the same value
as `adrop autostart on|off`; an update keeps `off`), adds a Start Menu entry
and an entry in "Installed apps". It stops a running adrop of this user before
replacing files and starts the daemon again afterwards. Silent:
`adrop-windows-setup.exe /S`; `/S /relaunch` also reopens the window (the
updater uses it). Removal leaves `%AppData%\adrop` (keys, paired devices) in
place.

Build it on Linux (needs NSIS 3 with the 64-bit stubs and 7z):

```sh
make windows-installer ADROP_WINDOW_WINDOWS=<dir with adrop-gui.exe>
```

The window bundle (`flutter build windows --release` in `app/`) is built on
Windows only, normally by the `window-windows` job of
`.github/workflows/release.yml`. `make windows` still cross-builds the bare
`adrop.exe` and `adrop-daemon.exe`.

### Arch Linux

`adrop-arch-x86_64.pkg.tar.zst` installs system-wide: `/usr/bin/adrop` (CLI
and daemon; `adrop-daemon` is a symlink to it), the window in `/usr/lib/adrop`
with `/usr/bin/adrop-gui`, the user unit `/usr/lib/systemd/user/adrop.service`,
the app-menu entry and the icons. The first time:

```sh
sudo pacman -U adrop-arch-x86_64.pkg.tar.zst
systemctl --user daemon-reload
systemctl --user enable --now adrop
```

An earlier `make install` / `make app-install` in `~/.local` shadows the
package: `~/.local/bin` comes first on `PATH`, and the unit in
`~/.config/systemd/user` overrides the packaged one (it runs
`~/.local/bin/adrop-daemon`). Remove it first, from this repository:

```sh
make uninstall app-uninstall   # stops the daemon, removes ~/.local/bin/adrop*,
                               # ~/.config/systemd/user/adrop.service, the window
```

(`make dolphin-install PREFIX=/usr` points the Dolphin menu at `/usr/bin/adrop`.)
Keys and paired devices in `~/.config/adrop` stay. Later updates install from
the window's update row or `adrop update install`: pkexec asks for the
password, `pacman -U` installs the new package, the daemon restarts, and an
update started from the window reopens it. Build the package locally with
`scripts/package-arch.sh [commit]` (makepkg from the committed tree; installs
nothing) → `dist/adrop-arch-x86_64.pkg.tar.zst`.

### Releases and updates

Versions come from git tags `vX.Y.Z` (`scripts/version.sh`). A release lives
in the GitHub Releases of this repository under fixed names:
`adrop-windows-setup.exe`, `adrop-android-arm64.apk`,
`adrop-arch-x86_64.pkg.tar.zst`, `adrop-linux-amd64.tar.gz` (the `adrop`
binary) and `latest.json` (version, version code, SHA-256 of the Windows,
Android and Arch files). adrop looks at
`releases/latest/download/latest.json` only when asked to check for updates;
it never polls. Windows, Android and the Arch package install an update from
the app; any other Linux install gets the release page.

To release:

```sh
git tag v0.2.0 && git push origin v0.2.0
gh workflow run release.yml -f ref=v0.2.0   # Windows window, installer, Arch package, Linux tarball
make release-dry-run                        # artifact + local APK + latest.json, no release
scripts/publish.sh                          # draft release, check, publish
```

`release.yml` builds and publishes nothing; `scripts/publish.sh` downloads its
artifact, builds the APK locally (`make app-android`), writes `latest.json`
and publishes the release.

## Usage

```sh
adrop                         # open the window (adrop-gui)
adrop daemon                  # run the resident daemon (normally via systemd)
adrop status                  # show this device's identity & trusted count
adrop pair show               # display pairing QR, wait for a peer to pair
adrop pair add <uri>          # trust a scanned adrop://pair?d=... URI
adrop devices                 # list trusted devices
adrop revoke <name|fp-prefix> # revoke (untrust) a device
adrop send [<peer>] <file...> # send files (one session) to a peer
adrop clip [<peer>] [text]    # push clipboard (or given text) to a peer
adrop nearby                  # adrop devices on the LAN (ADROP_TAP_PAIR=1 to pair)
adrop pair with <device>      # pair with a nearby device by comparing a code
adrop pair accept             # answer a pairing started on the other device
adrop ping <peer>             # signed ping over Reticulum (ADROP_RNS=1)
adrop queue [rm <id>]         # sends waiting for their device to be reachable
```

`<peer>` is optional after the first send — it defaults to the last-used peer.

`<peer>` is a device name or a fingerprint prefix (≥ 8 hex chars).

### Pairing two devices

On device A:

```sh
adrop pair show      # shows QR + URI, then waits
```

On device B, scan the QR (or copy the URI) and run:

```sh
adrop pair add 'adrop://pair?d=...'
```

Both devices now trust each other and can `send`/`clip` in either direction.

## Configuration

State lives under `$XDG_CONFIG_HOME/adrop` (or `~/.config/adrop`):

- `identity.key` / `identity.crt` — this device's ECDSA P-256 TLS identity.
- `devices.json` — trusted peers (name, pinned fingerprint, last address).

### Environment variables

| Variable             | Purpose                     | Default                       |
| -------------------- | --------------------------- | ----------------------------- |
| `ADROP_CONFIG_DIR`   | config/state directory      | `~/.config/adrop`             |
| `ADROP_SOCKET`       | CLI↔daemon Unix socket path | `$XDG_RUNTIME_DIR/adrop.sock` |
| `ADROP_PORT`         | peer TLS listen port        | `53127`                       |
| `ADROP_NAME`         | advertised device name      | system hostname               |
| `ADROP_ADVERTISE_IP` | LAN IP in the pairing QR    | auto-detected (non-loopback)  |
| `ADROP_DOWNLOAD_DIR` | where received files land   | `~/Downloads`                 |

**`ADROP_NAME`** lets you give the PC a friendly name without changing the system
hostname:

```sh
ADROP_NAME=thinkpad-x1 adrop daemon
# or via a systemd unit override:
# [Service]
# Environment=ADROP_NAME=thinkpad-x1
```

**`ADROP_PORT`** is useful when running a second instance or when port 53127 is
taken:

```sh
ADROP_PORT=8877 adrop daemon
```

## Protocol

Application messages run over the pinned-TLS stream, framed as
`[4-byte big-endian length][JSON header][payload]`. A session is:

- `Hello` exchange (both sides identify by fingerprint + name + listen address)
- `SessionStart` (kind = `files` | `clipboard`)
- For files: `FileHeader` / `Chunk`… / `FileEnd` (repeated per file), `SessionEnd`
- For clipboard: `ClipboardData`, `SessionEnd`
- `Ack` messages carry success or error per file and per session.

The fingerprint exchanged in `Hello` is SHA-256 of the certificate DER bytes,
encoded as lowercase hex (64 chars). See [`internal/proto`](internal/proto/proto.go).

## Layout

```
cmd/adrop/            CLI + daemon entrypoint (a bare `adrop` runs adrop-gui)
core/                 the daemon as an embeddable core for the phone app (gomobile)
cmd/adrop-relay/      optional local FCM wake relay
internal/config/      identity (TLS cert) + trusted-device store
internal/proto/       wire framing & message types
internal/transport/   pinned mutual-TLS dial/listen
internal/pairing/     QR pairing payload encode/decode + terminal render
internal/clipboard/   wl-copy / wl-paste wrappers
internal/notify/      notify-send wrapper
internal/ipc/         CLI↔daemon Unix-socket control protocol
internal/daemon/      daemon: receive, send, pairing, IPC handling
internal/mdns/        _adrop._tcp advertise/browse via avahi
internal/fcm/         FCM HTTP v1 sender used by adrop-relay
internal/rns/         Reticulum endpoint and hub manager (outside the LAN)
internal/direct/      direct channel: ICE + STUN + QUIC with pinned TLS
app/                  Flutter app: the PC window and the phone app
packaging/systemd/    systemd user unit
packaging/arch/       Arch Linux PKGBUILD (scripts/package-arch.sh)
packaging/icons/      app icon (scripts/make-icon.py)
```

## Status vs. SPEC

Implemented: QR pairing, pinned-TLS transport, bidirectional multi-file and
folder transfer with SHA-256 verification, resume of interrupted files on the
PC, auto-rename on collision, clipboard push, notifications, Unix-socket IPC,
systemd user unit, device revocation, self-healing stored peer address on every
inbound connect, mDNS address updates for paired devices, optional FCM wake of
the phone via `adrop-relay`.

Not yet (see [`PLAN.md`](PLAN.md)): discovery of unpaired devices and
tap-to-pair, transfers outside a shared LAN, a phone that receives while the
app is closed, the shared Go core and Flutter UI, Windows. Without a step in
the plan: rich clipboard formats, per-file progress.

### Folder protocol extension

Receivers advertise `folders: true` in Hello. Senders require it whenever a
manifest includes relative paths or directory entries; older receivers get an
explicit update error instead of a flattened transfer. A directory entry has
`is_dir: true`, `rel_path`, `size: 0`, and an empty `sha256`. It uses the same
resume/header/end/ack sequence as a file, with no chunks and a zero resume offset.
Relative paths include the selected root folder. Absolute paths, traversal,
backslashes, colons and empty components are rejected.

On PC existing directories are reused and colliding files get numbered names.
On Android folders are written to Downloads through MediaStore: each incoming
root gets a name adrop has not used there yet (`tree`, `tree (1)`, …) and
descendants use that same root. MediaStore cannot hold an empty directory, so
empty folders are not recreated on Android. Android folder transfers are
restarted after interruption; PC file contents retain the existing resume support.
