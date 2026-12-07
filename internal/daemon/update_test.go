package daemon

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"io"
	"log"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/shafed/adrop/internal/config"
	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/update"
	"github.com/shafed/adrop/internal/version"
)

// releaseServer serves latest.json of release 0.2.0 with a Windows installer
// and an Arch package (both the bytes of installer), the way GitHub Releases
// lays it out, so the update IPC is tested without the network.
func releaseServer(t *testing.T, installer []byte, sha string) *httptest.Server {
	t.Helper()
	if sha == "" {
		h := sha256.Sum256(installer)
		sha = hex.EncodeToString(h[:])
	}
	manifest, _ := json.Marshal(update.Manifest{Version: "0.2.0", Code: 200_000, Files: map[string]update.File{
		update.Windows: {File: "adrop-windows-setup.exe", SHA256: sha},
		update.Arch:    {File: "adrop-arch-x86_64.pkg.tar.zst", SHA256: sha},
	}})
	mux := http.NewServeMux()
	mux.HandleFunc("/latest.json", func(w http.ResponseWriter, _ *http.Request) { w.Write(manifest) })
	mux.HandleFunc("/download/v0.2.0/adrop-windows-setup.exe", func(w http.ResponseWriter, _ *http.Request) { w.Write(installer) })
	mux.HandleFunc("/download/v0.2.0/adrop-arch-x86_64.pkg.tar.zst", func(w http.ResponseWriter, _ *http.Request) { w.Write(installer) })
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	return srv
}

// updateDaemon is a daemon (through New, as the CLI builds it) whose updater
// runs version current on platform against srv.
func updateDaemon(t *testing.T, srv *httptest.Server, current, platform string) (*Daemon, string) {
	t.Helper()
	store, err := config.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	d, err := New(Options{
		Store:       store,
		Name:        "pc",
		AdvertiseIP: "127.0.0.1",
		DownloadDir: t.TempDir(),
		Logger:      log.New(io.Discard, "", 0),
		Updater: &update.Updater{
			Version:  current,
			Platform: platform,
			Manifest: srv.URL + "/latest.json",
			Releases: srv.URL + "/download/",
			Client:   srv.Client(),
			Dir:      dir,
		},
	})
	if err != nil {
		t.Fatal(err)
	}
	return d, dir
}

func TestIPCUpdateCheck(t *testing.T) {
	srv := releaseServer(t, []byte("MZ installer"), "")
	for _, tc := range []struct {
		current, platform  string
		newer, installable bool
	}{
		{"0.1.0", update.Windows, true, true},
		{"0.1.0", "linux", true, false},
		{"0.1.0", update.Arch, true, true},
		{"0.2.0", update.Windows, false, false},
		{"0.2.0", update.Arch, false, false},
		{"dev", update.Windows, true, true},
	} {
		d, _ := updateDaemon(t, srv, tc.current, tc.platform)
		resp := ipcCall(t, d, ipc.Request{Cmd: ipc.CmdUpdateCheck})
		if resp.Err != "" || resp.Update == nil {
			t.Fatalf("%s/%s: %+v", tc.current, tc.platform, resp)
		}
		u := resp.Update
		if u.Current != tc.current || u.Latest != "0.2.0" || u.Newer != tc.newer || u.Installable != tc.installable || u.Page != update.PageURL {
			t.Errorf("%s/%s: %+v", tc.current, tc.platform, *u)
		}
	}
}

func TestIPCUpdateCheckError(t *testing.T) {
	srv := httptest.NewServer(http.NotFoundHandler())
	t.Cleanup(srv.Close)
	d, _ := updateDaemon(t, srv, "0.1.0", update.Windows)
	resp := ipcCall(t, d, ipc.Request{Cmd: ipc.CmdUpdateCheck})
	if resp.Err == "" || resp.Update != nil {
		t.Fatalf("%+v", resp)
	}
}

func TestIPCUpdateDownload(t *testing.T) {
	installer := []byte("MZ installer")
	srv := releaseServer(t, installer, "")
	for platform, file := range map[string]string{
		update.Windows: "adrop-windows-setup.exe",
		// The daemon of the Arch package downloads the package; the client
		// installs it with pkexec.
		update.Arch: "adrop-arch-x86_64.pkg.tar.zst",
	} {
		t.Run(platform, func(t *testing.T) {
			d, dir := updateDaemon(t, srv, "0.1.0", platform)
			resp := ipcCall(t, d, ipc.Request{Cmd: ipc.CmdUpdateDownload})
			if resp.Err != "" || resp.Update == nil {
				t.Fatalf("%+v", resp)
			}
			want := filepath.Join(dir, file)
			if resp.Update.Path != want || resp.Update.Latest != "0.2.0" || resp.Line != want || !resp.Update.Installable {
				t.Errorf("%+v %+v", resp, *resp.Update)
			}
			got, err := os.ReadFile(want)
			if err != nil || string(got) != string(installer) {
				t.Fatalf("installer %q, %v", got, err)
			}
		})
	}
}

func TestIPCUpdateDownloadRefused(t *testing.T) {
	for _, tc := range []struct {
		name, current, platform, sha string
	}{
		{"not windows", "0.1.0", "linux", ""},
		{"darwin", "0.1.0", "darwin", ""},
		{"android key", "0.1.0", update.AndroidArm64, ""},
		{"up to date", "0.2.0", update.Windows, ""},
		{"bad sha", "0.1.0", update.Windows, strings.Repeat("0", 64)},
		{"arch up to date", "0.2.0", update.Arch, ""},
		{"arch bad sha", "0.1.0", update.Arch, strings.Repeat("0", 64)},
	} {
		t.Run(tc.name, func(t *testing.T) {
			srv := releaseServer(t, []byte("MZ installer"), tc.sha)
			d, dir := updateDaemon(t, srv, tc.current, tc.platform)
			resp := ipcCall(t, d, ipc.Request{Cmd: ipc.CmdUpdateDownload})
			if resp.Err == "" || resp.Update != nil {
				t.Fatalf("%+v", resp)
			}
			if entries, _ := os.ReadDir(dir); len(entries) != 0 {
				t.Errorf("left %v", entries)
			}
		})
	}
}

func TestIPCStatusVersion(t *testing.T) {
	srv := releaseServer(t, nil, "")
	d, _ := updateDaemon(t, srv, "0.1.0", update.Windows)
	resp := ipcCall(t, d, ipc.Request{Cmd: ipc.CmdStatus})
	if resp.Status == nil || resp.Status.Version != version.Shown(version.Version) {
		t.Fatalf("%+v", resp.Status)
	}
}

// TestDefaultUpdaterPlatform: a daemon built without Options.Updater checks
// for this host (update.ThisHost: a test binary is never the Arch package).
func TestDefaultUpdaterPlatform(t *testing.T) {
	store, err := config.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	d, err := New(Options{Store: store, AdvertiseIP: "127.0.0.1", Logger: log.New(io.Discard, "", 0)})
	if err != nil {
		t.Fatal(err)
	}
	if d.updater.Manifest != update.ManifestURL || d.updater.Platform != updatePlatform() {
		t.Errorf("%+v", d.updater)
	}
}
