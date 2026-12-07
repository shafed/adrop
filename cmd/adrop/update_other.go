//go:build !windows

package main

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"
	"os/exec"
	"regexp"
	"strings"
)

// startInstaller: there is an installer for Windows only (updateInstall
// installs the Arch package with installPackage and prints the release page
// elsewhere; it never gets here).
var startInstaller = func(string) error {
	return errors.New("the installer runs on Windows only")
}

// archScript runs as root under pkexec with the package path as $1 and its
// SHA-256 from latest.json as $2, so no part of either is parsed by the
// shell. The package lies in the user's cache, where any of the user's
// processes can replace it while the password is asked for: root copies it
// into a directory of its own, checks the copy and installs the copy.
// Exit 65: the copy is not the verified package.
const archScript = `set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
f="$d/${1##*/}"
cp -- "$1" "$f"
sum=$(sha256sum -- "$f")
if [ "${sum%% *}" != "$2" ]; then
	echo "adrop-update: $1 is not the package that was verified" >&2
	exit 65
fi
pacman -U --noconfirm -- "$f"`

// installPackage installs the downloaded Arch package whose SHA-256 is sum
// (updateInstall has checked that it lies in the update cache). A variable
// for tests.
var installPackage = func(path, sum string) error {
	pkexec, err := exec.LookPath("pkexec")
	if err != nil {
		return fmt.Errorf("no pkexec to install the package as root (pacman -S polkit): %w", err)
	}
	return archInstall(runTee, pkexec, path, sum)
}

// runner runs a program and returns its output (stdout and stderr) and exit
// code; err only when it could not be started.
type runner func(name string, args ...string) (out []byte, code int, err error)

// runTee runs a program on this terminal — pkexec asks for the password
// there when no graphical agent runs — and keeps a copy of its output.
func runTee(name string, args ...string) ([]byte, int, error) {
	var buf bytes.Buffer
	cmd := exec.Command(name, args...)
	cmd.Stdin = os.Stdin
	// One writer for both: exec then gives the program one pipe, and the
	// last line in buf is the last line it printed.
	w := io.MultiWriter(os.Stdout, &buf)
	cmd.Stdout, cmd.Stderr = w, w
	err := cmd.Run()
	var ee *exec.ExitError
	if errors.As(err, &ee) {
		return buf.Bytes(), ee.ExitCode(), nil
	}
	if err != nil {
		return buf.Bytes(), -1, err
	}
	return buf.Bytes(), 0, nil
}

// archInstall runs `pacman -U` on path as root through pkexec (archScript),
// then restarts the user's daemon (as this user, not root) so that it runs
// the new version. The package is removed from the cache once installed.
func archInstall(run runner, pkexec, path, sum string) error {
	if !hexSHA256.MatchString(sum) {
		return fmt.Errorf("the daemon gave no SHA-256 for %s", path)
	}
	out, code, err := run(pkexec, "/bin/sh", "-c", archScript, "adrop-update", path, sum)
	if err != nil {
		return fmt.Errorf("cannot run pkexec: %w", err)
	}
	if code != 0 {
		return pkexecError(code, out)
	}
	os.Remove(path)
	if out, code, err := run("systemctl", "--user", "try-restart", "adrop"); err != nil || code != 0 {
		why := lastLine(out)
		if err != nil {
			why = err.Error()
		}
		return fmt.Errorf("the update is installed, but the daemon did not restart (systemctl --user restart adrop): %s", why)
	}
	// try-restart does nothing to a unit that is not running: a daemon
	// started otherwise (adrop daemon) still runs the old version.
	if _, code, err := run("systemctl", "--user", "is-active", "--quiet", "adrop"); err != nil || code != 0 {
		return errors.New("the update is installed, but the adrop service of systemctl --user is not running: " +
			"restart the daemon yourself (systemctl --user enable --now adrop)")
	}
	return nil
}

var hexSHA256 = regexp.MustCompile(`^[0-9a-f]{64}$`)

// pkexecError explains pkexec's exit code: 126 — the password dialog was
// dismissed, 127 — not authorized (or pkexec failed); anything else is the
// exit of pacman.
func pkexecError(code int, out []byte) error {
	last := lastLine(out)
	switch code {
	case 65:
		return fmt.Errorf("not installed: %s", last)
	case 126:
		return errors.New("the install was cancelled: the password dialog was dismissed")
	case 127:
		if last == "" {
			last = "no polkit authentication agent?"
		}
		return fmt.Errorf("not authorized to install the update (pkexec): %s", last)
	}
	if last == "" {
		last = "no output"
	}
	return fmt.Errorf("pacman -U failed (exit %d): %s", code, last)
}

// lastLine is the last non-empty line of out.
func lastLine(out []byte) string {
	lines := strings.Split(strings.TrimSpace(string(out)), "\n")
	return strings.TrimSpace(lines[len(lines)-1])
}
