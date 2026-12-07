package update

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
)

// release serves latest.json and release files the way GitHub does:
// /latest.json and /download/v<version>/<file>.
type release struct {
	manifest string            // body of latest.json
	status   int               // latest.json status; 0 = 200
	files    map[string][]byte // "v<version>/<file>" -> body
	fileCode int               // file status; 0 = 200

	mu     sync.Mutex
	agents []string
	paths  []string
}

func (r *release) ServeHTTP(w http.ResponseWriter, req *http.Request) {
	r.mu.Lock()
	r.agents = append(r.agents, req.UserAgent())
	r.paths = append(r.paths, req.URL.Path)
	r.mu.Unlock()
	switch {
	case req.URL.Path == "/latest.json":
		if r.status != 0 {
			w.WriteHeader(r.status)
			return
		}
		w.Write([]byte(r.manifest))
	case strings.HasPrefix(req.URL.Path, "/download/"):
		if r.fileCode != 0 {
			w.WriteHeader(r.fileCode)
			return
		}
		body, ok := r.files[strings.TrimPrefix(req.URL.Path, "/download/")]
		if !ok {
			http.NotFound(w, req)
			return
		}
		w.Write(body)
	default:
		http.NotFound(w, req)
	}
}

func sum(b []byte) string {
	h := sha256.Sum256(b)
	return hex.EncodeToString(h[:])
}

func manifestJSON(t *testing.T, version string, code int64, files map[string]File) string {
	t.Helper()
	raw, err := json.Marshal(Manifest{Version: version, Code: code, Date: "2026-12-06", Files: files})
	if err != nil {
		t.Fatal(err)
	}
	return string(raw)
}

// serve starts r and returns an Updater for platform on current pointed at it.
func serve(t *testing.T, r *release, current, platform string) Updater {
	t.Helper()
	srv := httptest.NewServer(r)
	t.Cleanup(srv.Close)
	return Updater{
		Version:  current,
		Platform: platform,
		Manifest: srv.URL + "/latest.json",
		Releases: srv.URL + "/download/",
		Client:   srv.Client(),
		Dir:      t.TempDir(),
	}
}

var installer = []byte("MZ this is the installer")

// newerRelease is 0.2.0 with a Windows installer and an APK.
func newerRelease(t *testing.T) *release {
	return &release{
		manifest: manifestJSON(t, "0.2.0", 200_000, map[string]File{
			Windows:      {File: "adrop-windows-setup.exe", SHA256: sum(installer)},
			AndroidArm64: {File: "adrop-android-arm64.apk", SHA256: sum([]byte("apk"))},
		}),
		files: map[string][]byte{
			"v0.2.0/adrop-windows-setup.exe": installer,
			"v0.2.0/adrop-android-arm64.apk": []byte("apk"),
		},
	}
}

func TestCheck(t *testing.T) {
	for _, tc := range []struct {
		name        string
		current     string
		platform    string
		newer       bool
		installable bool
	}{
		{"older build", "0.1.0", Windows, true, true},
		{"older build v", "v0.1.0", Windows, true, true},
		{"commits after an older tag", "0.1.0.r7.gabc1234", AndroidArm64, true, true},
		{"equal", "0.2.0", Windows, false, false},
		{"newer build", "0.2.0.r1.gabc1234", Windows, false, false},
		{"newer release", "0.3.0", Windows, false, false},
		{"dev build", "dev", Windows, true, true},
		{"untagged build", "0.0.0-dev.gabc1234", Windows, true, true},
		{"no file for linux", "0.1.0", "linux", true, false},
		{"no platform", "0.1.0", "", true, false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			u := serve(t, newerRelease(t), tc.current, tc.platform)
			r, err := u.Check(context.Background())
			if err != nil {
				t.Fatal(err)
			}
			if r.Newer != tc.newer || r.Installable != tc.installable {
				t.Errorf("newer=%v installable=%v, want %v %v", r.Newer, r.Installable, tc.newer, tc.installable)
			}
			if r.Latest != "0.2.0" || r.Current != strings.TrimPrefix(tc.current, "v") || r.Page != PageURL {
				t.Errorf("result %+v", r)
			}
		})
	}
}

func TestCheckEmptyFileName(t *testing.T) {
	r := &release{manifest: manifestJSON(t, "0.2.0", 200_000, map[string]File{Windows: {SHA256: sum(installer)}})}
	res, err := serve(t, r, "0.1.0", Windows).Check(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if !res.Newer || res.Installable {
		t.Errorf("an entry without a file name must not be installable: %+v", res)
	}
}

func TestCheckErrors(t *testing.T) {
	for _, tc := range []struct {
		name string
		r    *release
	}{
		{"HTTP 404", &release{status: http.StatusNotFound}},
		{"HTTP 500", &release{status: http.StatusInternalServerError}},
		{"malformed JSON", &release{manifest: `{"version": "0.2.0", "code": `}},
		{"not JSON", &release{manifest: `<html>rate limited</html>`}},
		{"wrong types", &release{manifest: `{"version": 2, "code": "x"}`}},
		{"no version", &release{manifest: `{"code": 200000}`}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			if _, err := serve(t, tc.r, "0.1.0", Windows).Check(context.Background()); err == nil {
				t.Fatal("no error")
			}
		})
	}
}

func TestCheckNoServer(t *testing.T) {
	srv := httptest.NewServer(http.NotFoundHandler())
	url := srv.URL
	srv.Close()
	u := Updater{Version: "0.1.0", Platform: Windows, Manifest: url + "/latest.json", Dir: t.TempDir()}
	if _, err := u.Check(context.Background()); err == nil {
		t.Fatal("no error with the server gone")
	}
}

func TestUserAgent(t *testing.T) {
	r := newerRelease(t)
	u := serve(t, r, "0.1.0", Windows)
	if _, _, _, err := u.Download(context.Background()); err != nil {
		t.Fatal(err)
	}
	r.mu.Lock()
	defer r.mu.Unlock()
	if len(r.agents) != 2 {
		t.Fatalf("requests %v", r.paths)
	}
	for _, a := range r.agents {
		if a != "adrop" {
			t.Errorf("User-Agent %q", a)
		}
	}
	if r.paths[1] != "/download/v0.2.0/adrop-windows-setup.exe" {
		t.Errorf("file path %q", r.paths[1])
	}
}

func TestDownload(t *testing.T) {
	u := serve(t, newerRelease(t), "0.1.0", Windows)
	// A .part left by an earlier failed run is overwritten.
	os.WriteFile(filepath.Join(u.Dir, "adrop-windows-setup.exe.part"), []byte("stale junk, longer than the file"), 0o600)
	path, ver, _, err := u.Download(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if ver != "0.2.0" || path != filepath.Join(u.Dir, "adrop-windows-setup.exe") {
		t.Errorf("path %q version %q", path, ver)
	}
	got, err := os.ReadFile(path)
	if err != nil || string(got) != string(installer) {
		t.Fatalf("file %q, %v", got, err)
	}
	assertNoPart(t, u.Dir)
}

func TestDownloadAndroid(t *testing.T) {
	u := serve(t, newerRelease(t), "dev", AndroidArm64)
	path, ver, _, err := u.Download(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if ver != "0.2.0" || filepath.Base(path) != "adrop-android-arm64.apk" {
		t.Errorf("path %q version %q", path, ver)
	}
}

func TestDownloadCreatesDir(t *testing.T) {
	u := serve(t, newerRelease(t), "0.1.0", Windows)
	u.Dir = filepath.Join(u.Dir, "a", "b")
	if _, _, _, err := u.Download(context.Background()); err != nil {
		t.Fatal(err)
	}
}

func TestDownloadRefuses(t *testing.T) {
	for _, tc := range []struct {
		name, current, platform string
	}{
		{"equal", "0.2.0", Windows},
		{"newer build", "0.3.0", Windows},
		{"no file for linux", "0.1.0", "linux"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := newerRelease(t)
			u := serve(t, r, tc.current, tc.platform)
			if _, _, _, err := u.Download(context.Background()); err == nil {
				t.Fatal("no error")
			}
			r.mu.Lock()
			defer r.mu.Unlock()
			if len(r.paths) != 1 {
				t.Errorf("fetched a file: %v", r.paths)
			}
			assertEmpty(t, u.Dir)
		})
	}
}

func TestDownloadBadManifest(t *testing.T) {
	good := sum(installer)
	for _, tc := range []struct {
		name    string
		version string
		file    File
	}{
		{"sha256 upper case", "0.2.0", File{"adrop-windows-setup.exe", strings.ToUpper(good)}},
		{"sha256 short", "0.2.0", File{"adrop-windows-setup.exe", good[:63]}},
		{"sha256 not hex", "0.2.0", File{"adrop-windows-setup.exe", strings.Repeat("g", 64)}},
		{"sha256 empty", "0.2.0", File{"adrop-windows-setup.exe", ""}},
		{"file with a slash", "0.2.0", File{"../adrop-windows-setup.exe", good}},
		{"file with a backslash", "0.2.0", File{`..\adrop.exe`, good}},
		{"file with dots", "0.2.0", File{"adrop..exe", good}},
		{"file hidden", "0.2.0", File{".adrop.exe", good}},
		{"file absolute", "0.2.0", File{"/etc/passwd", good}},
		{"file with a space", "0.2.0", File{"adrop setup.exe", good}},
		{"version with a slash", "0.2.0/../x", File{"adrop-windows-setup.exe", good}},
		{"version with dots", "0..2", File{"adrop-windows-setup.exe", good}},
		{"version with a query", "0.2.0?x=1", File{"adrop-windows-setup.exe", good}},
	} {
		t.Run(tc.name, func(t *testing.T) {
			r := &release{
				manifest: manifestJSON(t, tc.version, 200_000, map[string]File{Windows: tc.file}),
				files:    map[string][]byte{},
			}
			u := serve(t, r, "0.1.0", Windows)
			if _, _, _, err := u.Download(context.Background()); err == nil {
				t.Fatal("no error")
			}
			r.mu.Lock()
			defer r.mu.Unlock()
			if len(r.paths) != 1 {
				t.Errorf("fetched a file: %v", r.paths)
			}
			assertEmpty(t, u.Dir)
		})
	}
}

func TestDownloadSHAMismatch(t *testing.T) {
	r := newerRelease(t)
	r.files["v0.2.0/adrop-windows-setup.exe"] = []byte("MZ something else")
	u := serve(t, r, "0.1.0", Windows)
	_, _, _, err := u.Download(context.Background())
	if err == nil || !strings.Contains(err.Error(), "does not match") {
		t.Fatalf("err %v", err)
	}
	assertEmpty(t, u.Dir)
}

func TestDownloadHTTPError(t *testing.T) {
	for _, code := range []int{http.StatusNotFound, http.StatusForbidden, http.StatusBadGateway} {
		r := newerRelease(t)
		r.fileCode = code
		u := serve(t, r, "0.1.0", Windows)
		if _, _, _, err := u.Download(context.Background()); err == nil {
			t.Fatalf("HTTP %d: no error", code)
		}
		assertEmpty(t, u.Dir)
	}
}

func TestDownloadManifestHTTPError(t *testing.T) {
	u := serve(t, &release{status: http.StatusServiceUnavailable}, "0.1.0", Windows)
	if _, _, _, err := u.Download(context.Background()); err == nil {
		t.Fatal("no error")
	}
}

func TestDownloadOversize(t *testing.T) {
	old := maxSize
	maxSize = 16
	defer func() { maxSize = old }()

	big := []byte(strings.Repeat("x", 17))
	r := &release{
		manifest: manifestJSON(t, "0.2.0", 200_000, map[string]File{Windows: {File: "adrop-windows-setup.exe", SHA256: sum(big)}}),
		files:    map[string][]byte{"v0.2.0/adrop-windows-setup.exe": big},
	}
	u := serve(t, r, "0.1.0", Windows)
	_, _, _, err := u.Download(context.Background())
	if err == nil || !strings.Contains(err.Error(), "too large") {
		t.Fatalf("err %v", err)
	}
	assertEmpty(t, u.Dir)
}

// TestDownloadOversizeUnannounced: a body without Content-Length is still cut
// at the limit.
func TestDownloadOversizeUnannounced(t *testing.T) {
	old := maxSize
	maxSize = 16
	defer func() { maxSize = old }()

	big := []byte(strings.Repeat("x", 40))
	mux := http.NewServeMux()
	mux.HandleFunc("/latest.json", func(w http.ResponseWriter, _ *http.Request) {
		w.Write([]byte(manifestJSON(t, "0.2.0", 200_000, map[string]File{Windows: {File: "a.exe", SHA256: sum(big)}})))
	})
	mux.HandleFunc("/download/v0.2.0/a.exe", func(w http.ResponseWriter, _ *http.Request) {
		for i := 0; i < len(big); i += 8 {
			w.Write(big[i : i+8])
			w.(http.Flusher).Flush() // chunked: no Content-Length
		}
	})
	srv := httptest.NewServer(mux)
	defer srv.Close()
	u := Updater{Version: "0.1.0", Platform: Windows, Manifest: srv.URL + "/latest.json",
		Releases: srv.URL + "/download/", Client: srv.Client(), Dir: t.TempDir()}
	_, _, _, err := u.Download(context.Background())
	if err == nil || !strings.Contains(err.Error(), "too large") {
		t.Fatalf("err %v", err)
	}
	assertEmpty(t, u.Dir)
}

func TestDownloadCanceled(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	u := serve(t, newerRelease(t), "0.1.0", Windows)
	if _, _, _, err := u.Download(ctx); err == nil {
		t.Fatal("no error with a canceled context")
	}
	assertEmpty(t, u.Dir)
}

func TestNew(t *testing.T) {
	u := New(Windows)
	if u.Platform != Windows || u.Manifest != ManifestURL || u.Releases != ReleasesURL || u.Client == nil {
		t.Errorf("%+v", u)
	}
	if filepath.Base(u.Dir) != "update" || filepath.Base(filepath.Dir(u.Dir)) != "adrop" {
		t.Errorf("dir %q", u.Dir)
	}
}

func assertNoPart(t *testing.T, dir string) {
	t.Helper()
	parts, _ := filepath.Glob(filepath.Join(dir, "*.part"))
	if len(parts) != 0 {
		t.Errorf("left %v", parts)
	}
}

// assertEmpty: a failed download leaves nothing behind (dir may not exist).
func assertEmpty(t *testing.T, dir string) {
	t.Helper()
	entries, err := os.ReadDir(dir)
	if err != nil && !os.IsNotExist(err) {
		t.Fatal(err)
	}
	for _, e := range entries {
		t.Errorf("left %s", e.Name())
	}
}

func TestCheckNoRelease(t *testing.T) {
	srv := httptest.NewServer(http.NotFoundHandler())
	defer srv.Close()
	u := Updater{Version: "0.1.0", Platform: Windows, Manifest: srv.URL + "/latest.json", Dir: t.TempDir()}
	if _, err := u.Check(context.Background()); err != ErrNoRelease {
		t.Fatalf("err = %v, want ErrNoRelease", err)
	}
	r := &release{manifest: "{}", status: http.StatusInternalServerError}
	u = serve(t, r, "0.1.0", Windows)
	if _, err := u.Check(context.Background()); err == nil || err == ErrNoRelease {
		t.Fatalf("HTTP 500: err = %v, want an HTTP error", err)
	}
}

func TestInDir(t *testing.T) {
	dir := t.TempDir()
	cases := []struct {
		path string
		want bool
	}{
		{filepath.Join(dir, "adrop-windows-setup.exe"), true},
		{filepath.Join(dir, "sub", "adrop-windows-setup.exe"), false},
		{filepath.Join(dir, "..", "adrop-windows-setup.exe"), false},
		{filepath.Join(filepath.Dir(dir), "x.exe"), false},
		{"adrop-windows-setup.exe", false},
		{"", false},
	}
	for _, c := range cases {
		if got := InDir(c.path, dir); got != c.want {
			t.Errorf("InDir(%q) = %v, want %v", c.path, got, c.want)
		}
	}
}
