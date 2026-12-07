//go:build !windows

package main

import (
	"bufio"
	"encoding/json"
	"net"
	"path/filepath"
	"strings"
	"sync"
	"testing"

	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/update"
)

// commands records what a fake daemon was asked.
type commands struct {
	mu   sync.Mutex
	cmds []ipc.Command
}

func (c *commands) get() []ipc.Command {
	c.mu.Lock()
	defer c.mu.Unlock()
	return append([]ipc.Command(nil), c.cmds...)
}

// fakeDaemon answers each IPC connection on ADROP_SOCKET with answer(req)
// and records the commands it got.
func fakeDaemon(t *testing.T, answer func(ipc.Request) []ipc.Response) *commands {
	t.Helper()
	sock := filepath.Join(t.TempDir(), "adrop.sock")
	t.Setenv("ADROP_SOCKET", sock)
	ln, err := net.Listen("unix", sock)
	if err != nil {
		t.Skipf("no unix socket: %v", err)
	}
	t.Cleanup(func() { ln.Close() })
	cmds := &commands{}
	go func() {
		for {
			conn, err := ln.Accept()
			if err != nil {
				return
			}
			var req ipc.Request
			if json.NewDecoder(bufio.NewReader(conn)).Decode(&req) == nil {
				cmds.mu.Lock()
				cmds.cmds = append(cmds.cmds, req.Cmd)
				cmds.mu.Unlock()
				enc := json.NewEncoder(conn)
				for _, r := range answer(req) {
					enc.Encode(r)
				}
			}
			conn.Close()
		}
	}()
	return cmds
}

func withInstalls(t *testing.T, on bool, start func(string) error) {
	oldOn, oldStart := installsUpdates, startInstaller
	installsUpdates, startInstaller = on, start
	t.Cleanup(func() { installsUpdates, startInstaller = oldOn, oldStart })
}

// installerPath is where the daemon puts the installer: the update cache.
var installerPath = filepath.Join(update.New(update.Windows).Dir, "adrop-windows-setup.exe")

func checkAnswer(info ipc.UpdateInfo) func(ipc.Request) []ipc.Response {
	return func(req ipc.Request) []ipc.Response {
		switch req.Cmd {
		case ipc.CmdUpdateCheck:
			return []ipc.Response{{Update: &info, Done: true}}
		case ipc.CmdUpdateDownload:
			i := info
			i.Path = installerPath
			return []ipc.Response{{Line: "downloading the update"}, {Update: &i, Line: i.Path, Done: true}}
		}
		return []ipc.Response{{Err: "unknown command", Done: true}}
	}
}

func TestUpdateCheckPrints(t *testing.T) {
	for _, tc := range []struct {
		name     string
		info     ipc.UpdateInfo
		installs bool
		want     string
	}{
		{"up to date", ipc.UpdateInfo{Current: "0.2.0", Latest: "0.2.0", Page: update.PageURL}, true, "up to date"},
		{"windows", ipc.UpdateInfo{Current: "0.1.0", Latest: "0.2.0", Newer: true, Installable: true, Page: update.PageURL}, true, "adrop update install"},
		{"linux", ipc.UpdateInfo{Current: "0.1.0", Latest: "0.2.0", Newer: true, Page: update.PageURL}, false, update.PageURL},
	} {
		t.Run(tc.name, func(t *testing.T) {
			withInstalls(t, tc.installs, nil)
			fakeDaemon(t, checkAnswer(tc.info))
			var out strings.Builder
			if err := updateCheck(&out); err != nil {
				t.Fatal(err)
			}
			if !strings.Contains(out.String(), tc.want) || !strings.Contains(out.String(), "latest:    0.2.0") {
				t.Errorf("output:\n%s", out.String())
			}
		})
	}
}

func TestUpdateCheckDaemonError(t *testing.T) {
	fakeDaemon(t, func(ipc.Request) []ipc.Response {
		return []ipc.Response{{Err: "update check: HTTP 404", Done: true}}
	})
	var out strings.Builder
	if err := updateCheck(&out); err == nil || !strings.Contains(err.Error(), "404") {
		t.Fatalf("err %v", err)
	}
}

func TestUpdateInstallWindows(t *testing.T) {
	var started string
	withInstalls(t, true, func(p string) error { started = p; return nil })
	cmds := fakeDaemon(t, checkAnswer(ipc.UpdateInfo{Current: "0.1.0", Latest: "0.2.0", Newer: true, Installable: true}))
	var out strings.Builder
	if err := updateInstall(&out); err != nil {
		t.Fatal(err)
	}
	if started != installerPath {
		t.Errorf("started %q", started)
	}
	if got := cmds.get(); len(got) != 1 || got[0] != ipc.CmdUpdateDownload {
		t.Errorf("commands %v", got)
	}
}

func TestUpdateInstallDownloadFails(t *testing.T) {
	started := false
	withInstalls(t, true, func(string) error { started = true; return nil })
	fakeDaemon(t, func(ipc.Request) []ipc.Response {
		return []ipc.Response{{Err: "update download: sha256 mismatch", Done: true}}
	})
	var out strings.Builder
	if err := updateInstall(&out); err == nil {
		t.Fatal("no error")
	}
	if started {
		t.Error("started an installer after a failed download")
	}
}

func TestUpdateInstallElsewhere(t *testing.T) {
	withInstalls(t, false, func(string) error { t.Error("started an installer"); return nil })
	cmds := fakeDaemon(t, checkAnswer(ipc.UpdateInfo{}))
	var out strings.Builder
	if err := updateInstall(&out); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(out.String(), update.PageURL) || len(cmds.get()) != 0 {
		t.Errorf("output %q, commands %v", out.String(), cmds.get())
	}
}

func TestUpdateInstallRefusesForeignPath(t *testing.T) {
	started := false
	withInstalls(t, true, func(string) error { started = true; return nil })
	fakeDaemon(t, func(r ipc.Request) []ipc.Response {
		return []ipc.Response{{Update: &ipc.UpdateInfo{Newer: true, Installable: true,
			Path: filepath.Join(t.TempDir(), "adrop-windows-setup.exe")}, Done: true}}
	})
	var out strings.Builder
	if err := updateInstall(&out); err == nil || started {
		t.Fatalf("err %v, started %v", err, started)
	}
}
