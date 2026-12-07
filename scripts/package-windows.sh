#!/usr/bin/env bash
# The Windows installer: dist/adrop-windows-setup.exe.
#
#   ADROP_WINDOW_WINDOWS=<dir> scripts/package-windows.sh <version>
#
# <version> is what scripts/version.sh prints (a leading v is dropped). The
# script cross-builds adrop.exe (console) and adrop-daemon.exe (-H=windowsgui:
# no console window at login) with the version in
# github.com/shafed/adrop/internal/version.Version, takes the Flutter window
# bundle (adrop-gui.exe, its DLLs, data\) from ADROP_WINDOW_WINDOWS — Flutter
# builds Windows only on Windows, so this is the artifact of the window-windows
# job of .github/workflows/release.yml — and runs makensis on
# packaging/windows/adrop.nsi.
#
# Then it checks the result: 7z lists the installer and every file that must
# be installed has to be there; 7z unpacks it and each file has to be
# byte-identical to the staged one; adrop-daemon.exe must be a GUI-subsystem
# PE and adrop.exe a console one. Needs go, makensis (NSIS 3 with the
# amd64-unicode stubs) and 7z.
#
# Exit: 0 — installer built and checked, 1 — a check failed, 2 — no build.
set -Eeuo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
dist=$root/dist
setup=$dist/adrop-windows-setup.exe

die() { printf 'package-windows: %s\n' "$*" >&2; exit 2; }

(( $# == 1 )) || die "usage: ADROP_WINDOW_WINDOWS=<window bundle> scripts/package-windows.sh <version>"
version=${1#v}
# The version goes into the binaries, the installer's properties and the
# Uninstall entry.
[[ $version =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || die "bad version: $1"

window=${ADROP_WINDOW_WINDOWS:-}
[[ -n $window ]] || die "ADROP_WINDOW_WINDOWS is not set: the Flutter window bundle (flutter build windows --release, app/build/windows/x64/runner/Release)"
[[ -f $window/adrop-gui.exe ]] || die "$window has no adrop-gui.exe"
[[ -d $window/data ]] || die "$window has no data/"

command -v go >/dev/null || die "go not found"
command -v makensis >/dev/null || die "makensis not found: install NSIS 3 (Arch: yay -S nsis)"
command -v 7z >/dev/null || die "7z not found: needed to check the installer (Arch: pacman -S 7zip)"

# The Windows file version: four numbers, X.Y.Z and the commits after the tag.
if [[ $version =~ ^([0-9]+)\.([0-9]+)\.([0-9]+)(\.r([0-9]+))? ]]; then
  filever=${BASH_REMATCH[1]}.${BASH_REMATCH[2]}.${BASH_REMATCH[3]}.${BASH_REMATCH[5]:-0}
else
  filever=0.0.0.0
fi

stage=$(mktemp -d "${TMPDIR:-/tmp}/adrop-package-windows.XXXXXX")
trap 'rm -rf "$stage"' EXIT

printf 'package-windows: building %s\n' "$version"
ldflags="-X github.com/shafed/adrop/internal/version.Version=$version"
build() {
  (cd "$root" && CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath "$@")
}
build -ldflags "$ldflags" -o "$stage/adrop.exe" ./cmd/adrop || die "adrop.exe build failed"
build -ldflags "$ldflags -H=windowsgui" -o "$stage/adrop-daemon.exe" ./cmd/adrop || die "adrop-daemon.exe build failed"
cp "$root/packaging/windows/adrop.ico" "$stage/"
cp -r "$window" "$stage/window"

# The bundle's top-level entries, for the installer to copy and the
# uninstaller to remove exactly them. Names go into NSIS strings: nothing
# that could break out of the quotes.
names=()
while IFS= read -r -d '' p; do
  n=${p##*/}
  [[ $n =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || die "window bundle entry with an unexpected name: $n"
  case $n in adrop.exe | adrop-daemon.exe | adrop.ico | uninstall.exe) die "window bundle has $n, a name the installer uses" ;; esac
  names+=("$n")
done < <(find "$stage/window" -mindepth 1 -maxdepth 1 -print0 | sort -z)
{
  for n in "${names[@]}"; do
    if [[ -d $stage/window/$n ]]; then
      printf 'RMDir /r "$INSTDIR\\%s"\nFile /r "${STAGE}\\window\\%s"\n' "$n" "$n"
    else
      printf 'File "${STAGE}\\window\\%s"\n' "$n"
    fi
  done
} >"$stage/bundle-install.nsh"
{
  for n in "${names[@]}"; do
    if [[ -d $stage/window/$n ]]; then
      printf 'RMDir /r "$INSTDIR\\%s"\n' "$n"
    else
      printf 'Delete "$INSTDIR\\%s"\n' "$n"
    fi
  done
} >"$stage/bundle-uninstall.nsh"

mkdir -p "$dist"
rm -f "$setup"
makensis -V2 -DVERSION="$version" -DFILEVERSION="$filever" -DSTAGE="$stage" -DOUTFILE="$setup" \
  "$root/packaging/windows/adrop.nsi" || die "makensis failed"

# --- checks -------------------------------------------------------------------

fail=0
check() { # check <name> <1 ok | 0 failed> <details>
  if (( $2 )); then
    printf 'PASS %s: %s\n' "$1" "$3"
  else
    printf 'FAIL %s: %s\n' "$1" "$3"
    fail=1
  fi
}

# Every file that lands in the program directory, relative to it.
want=$(
  printf '%s\n' adrop.exe adrop-daemon.exe adrop.ico
  (cd "$stage/window" && find . -type f -printf '%P\n')
)
want=$(sort <<<"$want")

# 7z lists the files of the program directory at the top, the plugins NSIS
# uses under $PLUGINSDIR; directories end up as their own entries.
listing=$(7z l -slt -ba "$setup") || die "7z cannot list $setup"
listed=$(sed -n 's/^Path = //p' <<<"$listing" | tr '\\' '/' | sort)
missing=$(comm -23 <(printf '%s\n' "$want") <(printf '%s\n' "$listed"))
[[ -z $missing ]] && ok=1 || ok=0
check listing "$ok" "$(wc -l <<<"$want") files expected${missing:+, missing: $(tr '\n' ' ' <<<"$missing")}"

unpacked=$stage/unpacked
7z x -y -o"$unpacked" "$setup" >/dev/null || die "7z cannot unpack $setup"
differ=()
while IFS= read -r f; do
  src=$stage/$f
  [[ -f $src ]] || src=$stage/window/$f
  cmp -s "$src" "$unpacked/$f" || differ+=("$f")
done <<<"$want"
(( ${#differ[@]} == 0 )) && ok=1 || ok=0
check contents "$ok" "${differ[*]:-every file identical to the staged one}"

# PE subsystem: e_lfanew is 4 bytes at 0x3C; Subsystem of the PE32+ optional
# header is 2 bytes at e_lfanew + 0x5C. 2 — GUI, 3 — console.
subsystem() {
  local lfanew
  lfanew=$(od -An -t u4 -j $((0x3C)) -N 4 "$1" | tr -d ' ')
  od -An -t u2 -j $((lfanew + 0x5C)) -N 2 "$1" | tr -d ' '
}
s=$(subsystem "$unpacked/adrop-daemon.exe")
[[ $s == 2 ]] && ok=1 || ok=0
check daemon-subsystem "$ok" "adrop-daemon.exe Subsystem=$s (want 2, GUI)"
s=$(subsystem "$unpacked/adrop.exe")
[[ $s == 3 ]] && ok=1 || ok=0
check cli-subsystem "$ok" "adrop.exe Subsystem=$s (want 3, console)"

# The version is linked in only when internal/version exists: -X on a
# missing symbol is silently ignored by the linker.
if [[ -d $root/internal/version ]]; then
  for exe in adrop.exe adrop-daemon.exe; do
    grep -qaF "$version" "$unpacked/$exe" && ok=1 || ok=0
    check "version-$exe" "$ok" "$version"
  done
else
  printf 'SKIP version: no internal/version in this tree\n'
fi

printf '\npackage-windows: %s (%s bytes)\n' "$setup" "$(stat -c %s "$setup")"
if (( fail )); then
  printf 'RESULT RED\n'
  exit 1
fi
printf 'RESULT GREEN\n'
