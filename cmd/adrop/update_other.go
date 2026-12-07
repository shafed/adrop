//go:build !windows

package main

import "errors"

// startInstaller: there is an installer for Windows only (updateInstall
// prints the release page elsewhere and never gets here).
var startInstaller = func(string) error {
	return errors.New("the installer runs on Windows only")
}
