#!/usr/bin/env bash
# Prints adrop's version, the one string every build carries (Go binaries via
# -ldflags -X .../internal/version.Version, the APK via --build-name):
#
#   scripts/version.sh [repo-dir]
#
#   on a tag vX.Y.Z           X.Y.Z
#   N commits after the tag   X.Y.Z.rN.gHASH
#   no tag in the history     0.0.0-dev.gHASH   (version code 0: any release is newer)
#
# No leading v: whoever shows the version adds it if it wants one. A dirty
# tree is not marked here.
set -Eeuo pipefail

root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
hash=$(git -C "$root" rev-parse --short HEAD)
if desc=$(git -C "$root" describe --tags --long --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null); then
  # v0.2.0-5-gabc1234: the tag, commits after it, the hash.
  rest=${desc%-g*}
  count=${rest##*-}
  tag=${rest%-*}
  tag=${tag#v}
  if [[ $count == 0 ]]; then
    printf '%s\n' "$tag"
  else
    printf '%s.r%s.g%s\n' "$tag" "$count" "$hash"
  fi
else
  printf '0.0.0-dev.g%s\n' "$hash"
fi
