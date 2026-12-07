// Command buildnumber prints the build number of a version for Flutter's
// --build-number (the APK's versionCode): version.Code, at least 1, since
// Android wants a positive one and dev builds have code 0.
//
//	go run ./internal/version/buildnumber "$(bash scripts/version.sh)"
package main

import (
	"fmt"
	"os"

	"github.com/shafed/adrop/internal/version"
)

func main() {
	if len(os.Args) != 2 {
		fmt.Fprintln(os.Stderr, "usage: buildnumber VERSION")
		os.Exit(2)
	}
	fmt.Println(number(os.Args[1]))
}

func number(v string) int64 { return max(version.Code(v), 1) }
