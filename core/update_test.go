package core

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"

	"github.com/shafed/adrop/internal/update"
)

// fakeRelease points the core's updater at a local release 0.2.0 with an APK
// for version current.
func fakeRelease(t *testing.T, current string, apk []byte) {
	t.Helper()
	h := sha256.Sum256(apk)
	manifest, _ := json.Marshal(update.Manifest{Version: "0.2.0", Code: 200_000, Files: map[string]update.File{
		update.AndroidArm64: {File: "adrop-android-arm64.apk", SHA256: hex.EncodeToString(h[:])},
	}})
	mux := http.NewServeMux()
	mux.HandleFunc("/latest.json", func(w http.ResponseWriter, _ *http.Request) { w.Write(manifest) })
	mux.HandleFunc("/download/v0.2.0/adrop-android-arm64.apk", func(w http.ResponseWriter, _ *http.Request) { w.Write(apk) })
	srv := httptest.NewServer(mux)
	t.Cleanup(srv.Close)
	old := newUpdater
	newUpdater = func() update.Updater {
		u := update.New(update.AndroidArm64)
		u.Version = current
		u.Manifest = srv.URL + "/latest.json"
		u.Releases = srv.URL + "/download/"
		u.Client = srv.Client()
		u.Dir = t.TempDir() // never used: UpdateDownload sets its own
		return u
	}
	t.Cleanup(func() { newUpdater = old })
}

func TestUpdateCheck(t *testing.T) {
	fakeRelease(t, "0.1.0", []byte("apk"))
	raw, err := UpdateCheck()
	if err != nil {
		t.Fatal(err)
	}
	var r update.Result
	if err := json.Unmarshal([]byte(raw), &r); err != nil {
		t.Fatal(err)
	}
	if r.Current != "0.1.0" || r.Latest != "0.2.0" || !r.Newer || !r.Installable || r.Page != update.PageURL {
		t.Errorf("%s", raw)
	}
}

func TestUpdateCheckUpToDate(t *testing.T) {
	fakeRelease(t, "0.2.0", []byte("apk"))
	raw, err := UpdateCheck()
	if err != nil {
		t.Fatal(err)
	}
	var r update.Result
	json.Unmarshal([]byte(raw), &r)
	if r.Newer || r.Installable {
		t.Errorf("%s", raw)
	}
}

func TestUpdateDownload(t *testing.T) {
	apk := []byte("PK the apk")
	fakeRelease(t, "dev", apk)
	dir := t.TempDir()
	path, err := UpdateDownload(dir)
	if err != nil {
		t.Fatal(err)
	}
	if path != filepath.Join(dir, "adrop-android-arm64.apk") {
		t.Errorf("path %q", path)
	}
	if got, _ := os.ReadFile(path); string(got) != string(apk) {
		t.Errorf("apk %q", got)
	}
	if _, err := UpdateDownload(""); err == nil {
		t.Error("no error without a dir")
	}
}

func TestUpdateDownloadUpToDate(t *testing.T) {
	fakeRelease(t, "0.2.0", []byte("apk"))
	if _, err := UpdateDownload(t.TempDir()); err == nil {
		t.Fatal("downloaded a release that is not newer")
	}
}
