// Package version holds the version this binary was built as and turns
// version strings into comparable codes.
//
// Builds set Version from scripts/version.sh:
//
//	go build -ldflags "-X github.com/shafed/adrop/internal/version.Version=$(scripts/version.sh)"
package version

import (
	"strconv"
	"strings"
)

// Version is the version of this build: "X.Y.Z" on a release tag,
// "X.Y.Z.rN.gHASH" N commits after it, "0.0.0-dev.gHASH" without a tag, and
// "dev" when the build did not set it.
var Version = "dev"

// Code turns a version into a number that orders releases:
// X*10^7 + Y*10^5 + Z*10^3 + min(N, 999), N being the commits after the tag
// (the ".rN" part). A leading v and a ".gHASH" tail are ignored. Anything
// else (dev builds, "0.0.0-dev.gHASH", garbage) is 0, so every release is
// newer.
func Code(v string) int64 {
	parts := strings.Split(strings.TrimPrefix(v, "v"), ".")
	if len(parts) < 3 {
		return 0
	}
	var n [3]int64
	for i := range n {
		x, err := strconv.ParseInt(parts[i], 10, 64)
		if err != nil || x < 0 {
			return 0
		}
		n[i] = x
	}
	var r int64
	if len(parts) > 3 && strings.HasPrefix(parts[3], "r") {
		if x, err := strconv.ParseInt(parts[3][1:], 10, 64); err == nil && x >= 0 {
			r = min(x, 999)
		}
	}
	return n[0]*10_000_000 + n[1]*100_000 + n[2]*1_000 + r
}

// Shown is the version for people: without a leading v.
func Shown(v string) string { return strings.TrimPrefix(v, "v") }
