#!/usr/bin/env bash
# The version of every build, from the git tags vX.Y.Z.
#
#   scripts/version.sh [repo-dir]
#
#   on the tag vX.Y.Z           X.Y.Z
#   N commits after the tag     X.Y.Z.rN.gHASH
#   no tag in the history       0.0.0-dev.gHASH
#
# No leading v. internal/version.Code turns the first two into a version code
# (X*10^7 + Y*10^5 + Z*10^3 + min(N,999)); a dev build has code 0, so every
# release is newer than it.
set -euo pipefail

root=${1:-$(cd "$(dirname "$0")/.." && pwd)}
hash=$(git -C "$root" rev-parse --short HEAD)
if desc=$(git -C "$root" describe --tags --long --match 'v[0-9]*.[0-9]*.[0-9]*' 2>/dev/null); then
  # v0.2.0-5-gabc1234: the tag, the commits after it, the hash.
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
