#!/usr/bin/env bash
# The Arch Linux package: dist/adrop-arch-x86_64.pkg.tar.zst.
#
#   scripts/package-arch.sh [commit]
#
# Builds packaging/arch/PKGBUILD from the committed <commit> (HEAD by default;
# uncommitted changes are NOT in the package). makepkg runs on a copy of the
# PKGBUILD in a temporary directory, with BUILDDIR, SRCDEST and PKGDEST there
# too: makepkg rewrites pkgver in the file it builds and leaves src/, pkg/ and
# logs next to it, and none of that may land in the repository.
#
# Then it checks the result: the files every install needs are in the
# package, adrop-daemon and adrop-gui are the expected symlinks, the unit runs
# /usr/bin/adrop-daemon, and the package's version is scripts/version.sh of
# the commit. namcap, when installed, prints its notes (they do not fail the
# build: it cannot see the programs adrop runs through exec).
#
# Needs makepkg (it refuses to run as root), go, git, clang, cmake, ninja,
# pkgconf and Flutter (ADROP_FLUTTER, else the build stand's, see PKGBUILD).
# Installs nothing. Exit: 0 — built and checked, 1 — a check failed,
# 2 — no build.
set -Eeuo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
dist=$root/dist
out=$dist/adrop-arch-x86_64.pkg.tar.zst

die() { printf 'package-arch: %s\n' "$*" >&2; exit 2; }
fail() { printf 'package-arch: FAIL: %s\n' "$*" >&2; exit 1; }

(( $# <= 1 )) || die "usage: scripts/package-arch.sh [commit]"
(( EUID != 0 )) || die "makepkg does not run as root"
for t in makepkg git bsdtar readelf; do
  command -v "$t" >/dev/null || die "no $t"
done
commit=$(git -C "$root" rev-parse --verify "${1:-HEAD}^{commit}") || die "no commit ${1:-HEAD}"
[[ -z ${1:-} && -n $(git -C "$root" status --porcelain) ]] &&
  printf 'package-arch: the tree has uncommitted changes; the package is %s without them\n' "${commit:0:12}" >&2

work=$(mktemp -d "${TMPDIR:-/tmp}/adrop-arch.XXXXXX")
trap 'rm -rf "$work"' EXIT
cp "$root/packaging/arch/PKGBUILD" "$work/PKGBUILD"
mkdir -p "$work/build" "$work/src" "$work/pkg"
printf 'package-arch: building %s in %s\n' "${commit:0:12}" "$work"
(
  cd "$work"
  ADROP_REPO=$root ADROP_COMMIT=$commit \
    BUILDDIR=$work/build SRCDEST=$work/src PKGDEST=$work/pkg LOGDEST=$work \
    PKGEXT=.pkg.tar.zst makepkg -f --noconfirm
) || die "makepkg failed"

shopt -s nullglob
built=("$work"/pkg/adrop-*.pkg.tar.zst)
shopt -u nullglob
(( ${#built[@]} == 1 )) || die "makepkg left ${#built[@]} packages: ${built[*]}"
pkg=${built[0]}

# --- checks ---------------------------------------------------------------------

files=$(bsdtar -tf "$pkg")
for f in usr/bin/adrop usr/bin/adrop-daemon usr/bin/adrop-gui \
  usr/lib/adrop/adrop-gui usr/lib/adrop/lib/libapp.so usr/lib/adrop/lib/libflutter_linux_gtk.so \
  usr/lib/adrop/data/icudtl.dat usr/lib/adrop/data/flutter_assets/ \
  usr/lib/systemd/user/adrop.service usr/share/applications/adrop-gui.desktop \
  usr/share/icons/hicolor/128x128/apps/adrop.png usr/share/icons/hicolor/256x256/apps/adrop.png \
  usr/share/icons/hicolor/512x512/apps/adrop.png; do
  grep -qxF "$f" <<<"$files" || fail "$f is not in the package"
done

x=$work/x
mkdir -p "$x"
bsdtar -xf "$pkg" -C "$x" .PKGINFO usr/bin usr/lib/systemd/user/adrop.service usr/share/applications/adrop-gui.desktop
[[ $(readlink "$x/usr/bin/adrop-daemon") == adrop ]] || fail "usr/bin/adrop-daemon is not a symlink to adrop"
[[ $(readlink "$x/usr/bin/adrop-gui") == /usr/lib/adrop/adrop-gui ]] || fail "usr/bin/adrop-gui is not a symlink to /usr/lib/adrop/adrop-gui"
grep -qx 'ExecStart=/usr/bin/adrop-daemon daemon' "$x/usr/lib/systemd/user/adrop.service" ||
  fail "the unit does not run /usr/bin/adrop-daemon daemon"
grep -qx 'Exec=adrop-gui' "$x/usr/share/applications/adrop-gui.desktop" || fail "the desktop file does not run adrop-gui"
# No library may look for others in the build tree.
bsdtar -xf "$pkg" -C "$x" usr/lib/adrop
while IFS= read -r -d '' so; do
  rp=$(readelf -d "$so" 2>/dev/null | sed -n 's/.*(RUNPATH).*\[\(.*\)\]/\1/p')
  [[ -z $rp || $rp == '$ORIGIN' || $rp == '$ORIGIN/lib' ]] || fail "${so#"$x"/} has RUNPATH $rp"
done < <(find "$x/usr/lib/adrop" -type f \( -name '*.so' -o -name adrop-gui \) -print0)

# The version of the commit: version.sh in makepkg's clone of it.
version=$(cd "$work/build/adrop/src/adrop" 2>/dev/null && bash scripts/version.sh .) || version=
[[ -n $version ]] || fail "cannot read the version of ${commit:0:12}"
pkgver=$(sed -n 's/^pkgver = //p' "$x/.PKGINFO")
[[ $pkgver == "${version//-/_}-1" ]] || fail "the package is $pkgver, the commit is $version"
reported=$("$x/usr/bin/adrop" version 2>&1 || true)
[[ $reported == *"$version"* ]] || fail "usr/bin/adrop version says '$reported', not $version"

mkdir -p "$dist"
cp "$pkg" "$out"
printf 'package-arch: %s (%s, %s bytes)\n' "$out" "$pkgver" "$(stat -c %s "$out")"
if command -v namcap >/dev/null; then
  printf 'package-arch: namcap notes:\n'
  namcap "$out" | sed 's/^/  /' || true
fi
