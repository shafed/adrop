//go:build !windows

package main

import (
	"errors"
	"os"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/update"
)

func TestUpdateInstallArch(t *testing.T) {
	var installed []string
	withInstalls(t, update.Arch,
		func(string) error { t.Error("started the Windows installer"); return nil },
		func(p string) error { installed = append(installed, p); return nil })
	cmds := fakeDaemon(t, downloadAnswer(ipc.UpdateInfo{Current: "0.1.0", Latest: "0.2.0", Newer: true, Installable: true}, packagePath))
	var out strings.Builder
	if err := updateInstall(&out); err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(installed, []string{packagePath}) {
		t.Errorf("installed %q", installed)
	}
	if got := cmds.get(); len(got) != 1 || got[0] != ipc.CmdUpdateDownload {
		t.Errorf("commands %v", got)
	}
	if s := out.String(); !strings.Contains(s, "installing 0.2.0") || !strings.Contains(s, "installed 0.2.0") {
		t.Errorf("output:\n%s", s)
	}
}

func TestUpdateInstallArchFails(t *testing.T) {
	withInstalls(t, update.Arch, nil, func(string) error {
		return errors.New("the install was cancelled: the password dialog was dismissed")
	})
	fakeDaemon(t, downloadAnswer(ipc.UpdateInfo{Latest: "0.2.0", Newer: true, Installable: true}, packagePath))
	var out strings.Builder
	err := updateInstall(&out)
	if err == nil || !strings.Contains(err.Error(), "cancelled") {
		t.Fatalf("err %v", err)
	}
	if strings.Contains(out.String(), "installed 0.2.0") {
		t.Errorf("output:\n%s", out.String())
	}
}

func TestUpdateInstallArchRefusesForeignPath(t *testing.T) {
	installed := false
	withInstalls(t, update.Arch, nil, func(string) error { installed = true; return nil })
	foreign := filepath.Join(t.TempDir(), "adrop-arch-x86_64.pkg.tar.zst")
	fakeDaemon(t, downloadAnswer(ipc.UpdateInfo{Latest: "0.2.0", Newer: true, Installable: true}, foreign))
	var out strings.Builder
	if err := updateInstall(&out); err == nil || installed {
		t.Fatalf("err %v, installed %v", err, installed)
	}
}

// call is one program run by archInstall.
type call struct {
	name string
	args []string
}

// fakeRun answers each run with the next result.
type result struct {
	out  string
	code int
	err  error
}

func fakeRun(results ...result) (runner, *[]call) {
	calls := &[]call{}
	return func(name string, args ...string) ([]byte, int, error) {
		*calls = append(*calls, call{name, args})
		if len(results) == 0 {
			return nil, 0, nil
		}
		r := results[0]
		results = results[1:]
		return []byte(r.out), r.code, r.err
	}, calls
}

func TestArchInstall(t *testing.T) {
	pkg := filepath.Join(t.TempDir(), "adrop-arch-x86_64.pkg.tar.zst")
	if err := os.WriteFile(pkg, []byte("pkg"), 0o600); err != nil {
		t.Fatal(err)
	}
	run, calls := fakeRun(result{out: "(1/1) upgrading adrop\n"}, result{})
	if err := archInstall(run, "/usr/bin/pkexec", pkg); err != nil {
		t.Fatal(err)
	}
	want := []call{
		{"/usr/bin/pkexec", []string{"/bin/sh", "-c", `pacman -U --noconfirm -- "$1"`, "adrop-update", pkg}},
		{"systemctl", []string{"--user", "try-restart", "adrop"}},
	}
	if !reflect.DeepEqual(*calls, want) {
		t.Errorf("calls\n%q\nwant\n%q", *calls, want)
	}
	if _, err := os.Stat(pkg); !os.IsNotExist(err) {
		t.Errorf("the package is still in the cache: %v", err)
	}
}

func TestArchInstallErrors(t *testing.T) {
	for _, tc := range []struct {
		name  string
		first result
		want  string
	}{
		{"dismissed", result{code: 126}, "cancelled"},
		{"not authorized", result{out: "Error executing command as another user: Not authorized\n", code: 127}, "Not authorized"},
		{"no agent", result{code: 127}, "not authorized"},
		{"pacman", result{out: "loading packages...\nerror: failed to init transaction (unable to lock database)\n", code: 1},
			"pacman -U failed (exit 1): error: failed to init transaction (unable to lock database)"},
		{"no pkexec", result{code: -1, err: errors.New("exec: no such file")}, "cannot run pkexec"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			pkg := filepath.Join(t.TempDir(), "adrop-arch-x86_64.pkg.tar.zst")
			os.WriteFile(pkg, []byte("pkg"), 0o600)
			run, calls := fakeRun(tc.first)
			err := archInstall(run, "/usr/bin/pkexec", pkg)
			if err == nil || !strings.Contains(err.Error(), tc.want) {
				t.Fatalf("err %v, want %q", err, tc.want)
			}
			// No restart after a failed install, and the package stays.
			if len(*calls) != 1 {
				t.Errorf("calls %q", *calls)
			}
			if _, err := os.Stat(pkg); err != nil {
				t.Errorf("the package is gone: %v", err)
			}
		})
	}
}

// TestRunTee: the exit code and the output come back; a program that cannot
// start is an error, not an exit code.
func TestRunTee(t *testing.T) {
	out, code, err := runTee("/bin/sh", "-c", "echo one; echo two >&2; exit 3")
	if err != nil || code != 3 || lastLine(out) != "two" {
		t.Fatalf("out %q, code %d, err %v", out, code, err)
	}
	if _, _, err := runTee(filepath.Join(t.TempDir(), "none")); err == nil {
		t.Fatal("no error for a missing program")
	}
}

func TestArchInstallRestartFails(t *testing.T) {
	pkg := filepath.Join(t.TempDir(), "adrop-arch-x86_64.pkg.tar.zst")
	run, _ := fakeRun(result{}, result{out: "Failed to connect to bus: No medium found\n", code: 1})
	err := archInstall(run, "/usr/bin/pkexec", pkg)
	if err == nil || !strings.Contains(err.Error(), "installed") || !strings.Contains(err.Error(), "No medium found") {
		t.Fatalf("err %v", err)
	}
}
