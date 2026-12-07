#!/usr/bin/env bash
# Publishes the release of the tag at HEAD in the GitHub Releases of the
# public repository shafed/adrop, where the update check of every adrop
# looks (internal/update):
#
#   releases/latest/download/latest.json
#     {"version": "0.2.0", "code": 200000, "date": "2026-12-06",
#      "files": {"windows":       {"file": "adrop-windows-setup.exe", "sha256": "…"},
#                "android-arm64": {"file": "adrop-android-arm64.apk", "sha256": "…"},
#                "arch":          {"file": "adrop-arch-x86_64.pkg.tar.zst", "sha256": "…"}}}
#   releases/download/v<version>/<file>
#
# plus adrop-linux-amd64.tar.gz (the adrop binary; it has no key in
# latest.json: an install from it updates through the release page). The names are fixed
# so that releases/latest/download/<name> never goes stale.
#
#   scripts/publish.sh             publish
#   scripts/publish.sh --dry-run   everything but the gh release calls; prints
#                                  latest.json and the staged files
#
# Runs on the owner's machine:
#   1. the tree is clean and HEAD is exactly at a tag vX.Y.Z (pushed: the
#      release is made with --verify-tag);
#   2. the PC files (Windows installer, Arch package, Linux tarball) come
#      from the artifact adrop-release of a successful
#      .github/workflows/release.yml run on this commit (start it with
#      `gh workflow run release.yml -f ref=vX.Y.Z`); its BUILD file must name
#      this version and commit;
#   3. the APK is built here (make app-android: the Android signing key is
#      local) with VERSION=<version>, from which the Makefile derives the core's
#      version, --build-name and --build-number, and is refused unless aapt2 reads exactly that
#      versionName and versionCode from it — an APK with a lower code than
#      latest.json would offer the same update forever;
#   4. the release is made as a DRAFT, its assets are compared with the staged
#      files (names and sizes), and only then it is published as latest. A
#      failed run deletes its draft; a release that already exists is never
#      replaced.
#
# For tests and reruns:
#   ADROP_PUBLISH_ARTIFACT_DIR  a directory with the CI artifact's files instead
#                               of downloading it (scripts/package-windows.sh
#                               output plus a BUILD file)
#   ADROP_PUBLISH_APK           an already built APK instead of make app-android
#                               (still checked with aapt2)
set -Eeuo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
repo=shafed/adrop

die() { printf 'publish: %s\n' "$*" >&2; exit 1; }

dry=
for a in "$@"; do
  case $a in
    --dry-run) dry=1 ;;
    *) die "usage: scripts/publish.sh [--dry-run]" ;;
  esac
done

cd "$root"
for t in python3 sha256sum git; do
  command -v "$t" >/dev/null || die "no $t"
done
if [[ -z $dry || -z ${ADROP_PUBLISH_ARTIFACT_DIR:-} ]]; then
  command -v gh >/dev/null || die "no gh (pacman -S github-cli; gh auth login)"
fi

# --- what is released -----------------------------------------------------------

[[ -z $(git status --porcelain) ]] || die "the tree is not clean: a release is a tagged commit"
tag=$(git describe --exact-match --tags --match 'v[0-9]*.[0-9]*.[0-9]*' HEAD 2>/dev/null) ||
  die "HEAD is not at a tag vX.Y.Z: git tag vX.Y.Z && git push origin vX.Y.Z"
[[ $tag =~ ^v([0-9]+)\.([0-9]+)\.([0-9]+)$ ]] || die "tag $tag is not vX.Y.Z"
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]} patch=${BASH_REMATCH[3]}
# The code is X*10^7 + Y*10^5 + Z*10^3 (internal/version.Code): Y and Z must
# stay below 100, or a later version could get a lower code.
(( 10#$minor < 100 && 10#$patch < 100 )) || die "$tag: minor and patch must be below 100 for the version code"
version=${tag#v}
[[ $("$here/version.sh" "$root") == "$version" ]] || die "scripts/version.sh does not say $version"
code=$(( 10#$major * 10000000 + 10#$minor * 100000 + 10#$patch * 1000 ))
commit=$(git rev-parse HEAD)
printf 'publish: %s (code %s) of %s%s\n' "$tag" "$code" "${commit:0:12}" "${dry:+ — dry run}"

work=$(mktemp -d "${TMPDIR:-/tmp}/adrop-publish.XXXXXX")
draft=
cleanup() {
  local rc=$?
  # Our draft never outlives a failed run; the tag stays.
  if [[ -n $draft && $(gh release view "$tag" --repo "$repo" --json isDraft --jq .isDraft 2>/dev/null) == true ]]; then
    gh release delete "$tag" --repo "$repo" --yes >/dev/null 2>&1 || true
  fi
  rm -rf "$work"
  exit "$rc"
}
trap cleanup EXIT

# --- the PC files from CI -------------------------------------------------------

if [[ -n ${ADROP_PUBLISH_ARTIFACT_DIR:-} ]]; then
  ci=$ADROP_PUBLISH_ARTIFACT_DIR
  printf 'publish: PC files from %s (ADROP_PUBLISH_ARTIFACT_DIR)\n' "$ci"
else
  run=$(gh run list --repo "$repo" --workflow release.yml --limit 100 \
    --json databaseId,headSha,status,conclusion |
    python3 -c 'import json,sys
c = sys.argv[1]
ok = [r for r in json.load(sys.stdin) if r["headSha"] == c and r["conclusion"] == "success"]
print(ok[0]["databaseId"] if ok else "")' "$commit")
  [[ -n $run ]] || die "no successful release.yml run on ${commit:0:12}: gh workflow run release.yml --repo $repo -f ref=$tag, wait for it (gh run watch), then run this again"
  ci=$work/ci
  printf 'publish: PC files from the run %s\n' "$run"
  gh run download "$run" --repo "$repo" --name adrop-release --dir "$ci" || die "cannot download the artifact of the run $run"
fi
[[ -f $ci/BUILD ]] || die "$ci has no BUILD file"
built_version=$(sed -n 1p "$ci/BUILD")
built_commit=$(sed -n 2p "$ci/BUILD")
[[ $built_version == "$version" && $built_commit == "$commit" ]] ||
  die "the CI files are of $built_version ${built_commit:0:12}, not of $version ${commit:0:12}"
for f in adrop-windows-setup.exe adrop-arch-x86_64.pkg.tar.zst adrop-linux-amd64.tar.gz; do
  [[ -s $ci/$f ]] || die "$ci has no $f"
done

# --- the APK, built here --------------------------------------------------------

if [[ -n ${ADROP_PUBLISH_APK:-} ]]; then
  apk=$ADROP_PUBLISH_APK
  printf 'publish: APK %s (ADROP_PUBLISH_APK)\n' "$apk"
else
  make app-android VERSION="$version" ||
    die "make app-android failed"
  apk=$root/app/build/app/outputs/flutter-apk/app-release.apk
fi
[[ -s $apk ]] || die "no APK at $apk"

aapt2=$(command -v aapt2 || true)
if [[ -z $aapt2 && -n ${ANDROID_HOME:-} ]]; then
  aapt2=$(ls -d "$ANDROID_HOME"/build-tools/*/aapt2 2>/dev/null | sort -V | tail -1)
fi
[[ -n $aapt2 ]] || die "no aapt2 (PATH or \$ANDROID_HOME/build-tools): it checks the APK's version"
badging=$("$aapt2" dump badging "$apk" 2>/dev/null | sed -n '1{/^package:/p}') || true
[[ $badging == *" versionCode='$code' "* && $badging == *" versionName='$version' "* ]] ||
  die "the APK is not versioned $version/$code: ${badging:-aapt2 cannot read $apk} (make app-android VERSION=... must pass --build-name/--build-number to flutter build apk)"
printf 'publish: APK %s\n' "${badging#package: }"

# --- staged files and latest.json ------------------------------------------------

stage=$work/stage
mkdir -p "$stage"
cp "$ci/adrop-windows-setup.exe" "$stage/adrop-windows-setup.exe"
cp "$ci/adrop-arch-x86_64.pkg.tar.zst" "$stage/adrop-arch-x86_64.pkg.tar.zst"
cp "$ci/adrop-linux-amd64.tar.gz" "$stage/adrop-linux-amd64.tar.gz"
cp "$apk" "$stage/adrop-android-arm64.apk"
sum() { sha256sum "$stage/$1" | awk '{print $1}'; }
python3 -c 'import datetime, json, sys
v, code, win, apk, arch = sys.argv[1:]
print(json.dumps({
    "version": v,
    "code": int(code),
    "date": datetime.date.today().isoformat(),
    "files": {
        "windows": {"file": "adrop-windows-setup.exe", "sha256": win},
        "android-arm64": {"file": "adrop-android-arm64.apk", "sha256": apk},
        "arch": {"file": "adrop-arch-x86_64.pkg.tar.zst", "sha256": arch},
    },
}, indent=1))' "$version" "$code" "$(sum adrop-windows-setup.exe)" "$(sum adrop-android-arm64.apk)" \
  "$(sum adrop-arch-x86_64.pkg.tar.zst)" >"$stage/latest.json"

assets=(adrop-windows-setup.exe adrop-android-arm64.apk adrop-arch-x86_64.pkg.tar.zst adrop-linux-amd64.tar.gz latest.json)
printf 'publish: staged\n'
(cd "$stage" && for f in "${assets[@]}"; do printf '  %-30s %10s  %s\n' "$f" "$(stat -c %s "$f")" "$(sha256sum "$f" | awk '{print $1}')"; done)
cat "$stage/latest.json"

if [[ -n $dry ]]; then
  printf 'publish: dry run: no release made\n'
  exit 0
fi

# --- the release ----------------------------------------------------------------------

gh release view "$tag" --repo "$repo" >/dev/null 2>&1 &&
  die "release $tag already exists: a published release is not replaced; tag a new version"
notes=$(cat <<NOTES
adrop $version

- Windows 10/11: adrop-windows-setup.exe (per user, no administrator rights)
- Android 10+ (arm64): adrop-android-arm64.apk
- Arch Linux: adrop-arch-x86_64.pkg.tar.zst — \`sudo pacman -U adrop-arch-x86_64.pkg.tar.zst\`, then \`systemctl --user daemon-reload && systemctl --user enable --now adrop\`; later updates install from the window or \`adrop update install\`. An earlier \`make install\` in ~/.local shadows the package: remove it first (\`make uninstall app-uninstall\` in the repository)
- Linux x86_64: adrop-linux-amd64.tar.gz — the adrop binary (CLI and daemon); the window: make app-install
NOTES
)
draft=1
gh release create "$tag" --repo "$repo" --verify-tag --draft \
  --title "adrop $version" --notes "$notes" \
  "${assets[@]/#/$stage/}" || die "gh release create failed"
want=$(cd "$stage" && stat -c '%n %s' "${assets[@]}" | sort)
got=$(gh release view "$tag" --repo "$repo" --json assets --jq '.assets[] | "\(.name) \(.size)"' | sort)
[[ $want == "$got" ]] || die "the draft $tag differs from the staged files:
$want
---
$got"
gh release edit "$tag" --repo "$repo" --draft=false --latest || die "gh release edit failed"
draft=
printf 'publish: %s → https://github.com/%s/releases/tag/%s\n' "$tag" "$repo" "$tag"
