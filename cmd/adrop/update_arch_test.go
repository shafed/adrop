//go:build !windows

package main

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"strings"
	"testing"

	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/update"
)

func TestUpdateInstallArch(t *testing.T) {
	var installed []string
	sum := withInstalls(t, update.Arch,
		func(string) error { t.Error("started the Windows installer"); return nil },
		func(p string) error { installed = append(installed, p); return nil })
	cmds := fakeDaemon(t, downloadAnswer(ipc.UpdateInfo{Current: "0.1.0", Latest: "0.2.0", Newer: true, Installable: true, SHA256: testSum}, packagePath))
	var out strings.Builder
	if err := updateInstall(&out); err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(installed, []string{packagePath}) || *sum != testSum {
		t.Errorf("installed %q, sha256 %q", installed, *sum)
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

// testSum is a SHA-256 as the daemon gives it.
const testSum = "abababababababababababababababababababababababababababababababab"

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
	run, calls := fakeRun(result{out: "(1/1) upgrading adrop\n"}, result{}, result{})
	if err := archInstall(run, "/usr/bin/pkexec", pkg, testSum); err != nil {
		t.Fatal(err)
	}
	want := []call{
		{"/usr/bin/pkexec", []string{"/bin/sh", "-c", archScript, "adrop-update", pkg, testSum}},
		{"systemctl", []string{"--user", "try-restart", "adrop"}},
		{"systemctl", []string{"--user", "is-active", "--quiet", "adrop"}},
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
		{"replaced", result{out: "adrop-update: /x is not the package that was verified\n", code: 65}, "not installed: adrop-update: /x is not the package"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			pkg := filepath.Join(t.TempDir(), "adrop-arch-x86_64.pkg.tar.zst")
			os.WriteFile(pkg, []byte("pkg"), 0o600)
			run, calls := fakeRun(tc.first)
			err := archInstall(run, "/usr/bin/pkexec", pkg, testSum)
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
	err := archInstall(run, "/usr/bin/pkexec", pkg, testSum)
	if err == nil || !strings.Contains(err.Error(), "installed") || !strings.Contains(err.Error(), "No medium found") {
		t.Fatalf("err %v", err)
	}
}

// TestArchInstallDaemonNotRunning: try-restart succeeds without starting a
// unit that was not running; that is said, not reported as a restart.
func TestArchInstallDaemonNotRunning(t *testing.T) {
	pkg := filepath.Join(t.TempDir(), "adrop-arch-x86_64.pkg.tar.zst")
	run, _ := fakeRun(result{}, result{}, result{code: 3})
	err := archInstall(run, "/usr/bin/pkexec", pkg, testSum)
	if err == nil || !strings.Contains(err.Error(), "is not running") {
		t.Fatalf("err %v", err)
	}
}

// TestArchInstallNoSum: without the SHA-256 nothing runs as root.
func TestArchInstallNoSum(t *testing.T) {
	run, calls := fakeRun()
	if err := archInstall(run, "/usr/bin/pkexec", "/x.pkg.tar.zst", ""); err == nil || len(*calls) != 0 {
		t.Fatalf("err %v, calls %q", err, *calls)
	}
}

// TestArchScriptSameInWindow: the window runs the same root script
// (app/lib/backend/arch_install.dart, ArchInstaller.script).
func TestArchScriptSameInWindow(t *testing.T) {
	b, err := os.ReadFile("../../app/lib/backend/arch_install.dart")
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(b), "static const script = r'''"+archScript+"''';") {
		t.Error("ArchInstaller.script differs from archScript")
	}
}

// TestArchScript runs the root script as this user with pacman replaced by
// a stub: the verified package is installed from root's own copy, a
// replaced one is not installed at all.
func TestArchScript(t *testing.T) {
	bin := t.TempDir()
	log := filepath.Join(t.TempDir(), "pacman.log")
	stub := "#!/bin/sh\nfor a; do last=$a; done\nprintf '%s\\n' \"$*\" > " + log + "\ncat \"$last\" >> " + log + "\n"
	if err := os.WriteFile(filepath.Join(bin, "pacman"), []byte(stub), 0o755); err != nil {
		t.Fatal(err)
	}
	pkg := filepath.Join(t.TempDir(), "adrop-arch-x86_64.pkg.tar.zst")
	os.WriteFile(pkg, []byte("pkg"), 0o600)
	got := sha256.Sum256([]byte("pkg"))
	sum := hex.EncodeToString(got[:])
	run := func(args ...string) (string, int) {
		cmd := exec.Command("/bin/sh", append([]string{"-c", archScript, "adrop-update"}, args...)...)
		cmd.Env = append(os.Environ(), "PATH="+bin+":"+os.Getenv("PATH"))
		out, err := cmd.CombinedOutput()
		var ee *exec.ExitError
		if errors.As(err, &ee) {
			return string(out), ee.ExitCode()
		}
		if err != nil {
			t.Fatal(err)
		}
		return string(out), 0
	}
	if out, code := run(pkg, sum); code != 0 {
		t.Fatalf("exit %d: %s", code, out)
	}
	b, _ := os.ReadFile(log)
	lines := strings.SplitN(string(b), "\n", 2)
	if !strings.HasPrefix(lines[0], "-U --noconfirm -- ") || strings.Contains(lines[0], pkg) ||
		!strings.HasSuffix(lines[0], "/adrop-arch-x86_64.pkg.tar.zst") || lines[1] != "pkg" {
		t.Errorf("pacman got:\n%s", b)
	}
	os.Remove(log)
	os.WriteFile(pkg, []byte("evil"), 0o600)
	if out, code := run(pkg, sum); code != 65 || !strings.Contains(out, "is not the package that was verified") {
		t.Errorf("exit %d: %s", code, out)
	}
	if _, err := os.Stat(log); !os.IsNotExist(err) {
		t.Error("pacman ran on a replaced package")
	}
}
