// Package update checks the latest adrop release and downloads its installer
// for this platform. It goes to the network only when called: the check is a
// button, the program never polls for updates by itself.
//
// Releases live in GitHub Releases of the public repository shafed/adrop.
// Each one carries latest.json:
//
//	{"version": "0.2.0", "code": 200000, "date": "2026-12-06",
//	 "files": {"windows": {"file": "adrop-windows-setup.exe", "sha256": "<hex>"},
//	           "android-arm64": {"file": "adrop-android-arm64.apk", "sha256": "<hex>"},
//	           "arch": {"file": "adrop-arch-x86_64.pkg.tar.zst", "sha256": "<hex>"}}}
//
// A release is newer when its code is above version.Code of the running
// build; it is installable here when it also has a file for this platform
// (Host.Platform: Linux has one only for the Arch package; any other install
// gets the release page). A downloaded file is
// kept only when its SHA-256 is the one latest.json names.
package update

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"github.com/shafed/adrop/internal/version"
)

const (
	// ManifestURL is latest.json of the latest release.
	ManifestURL = "https://github.com/shafed/adrop/releases/latest/download/latest.json"
	// ReleasesURL starts the address of a release file:
	// <ReleasesURL>v<version>/<file>.
	ReleasesURL = "https://github.com/shafed/adrop/releases/download/"
	// PageURL is the page of the latest release, with every build.
	PageURL = "https://github.com/shafed/adrop/releases/latest"
)

// Platform keys of latest.json "files".
const (
	Windows      = "windows"
	AndroidArm64 = "android-arm64"
	// Arch is the Arch Linux package (packaging/arch), installed by the
	// client with pkexec and pacman -U.
	Arch = "arch"
)

// maxSize bounds a downloaded file: installers are tens of megabytes, a
// larger one is not ours. A variable so tests can lower it.
var maxSize int64 = 512 << 20

// maxManifest bounds latest.json.
const maxManifest = 1 << 20

var (
	safeName  = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9._+-]*$`)
	hexSHA256 = regexp.MustCompile(`^[0-9a-f]{64}$`)
)

// Manifest is latest.json of a release.
type Manifest struct {
	Version string          `json:"version"`
	Code    int64           `json:"code"`
	Date    string          `json:"date"`
	Files   map[string]File `json:"files"`
}

// File is one release file and its SHA-256 (lowercase hex).
type File struct {
	File   string `json:"file"`
	SHA256 string `json:"sha256"`
}

// Result is what a check found.
type Result struct {
	Current     string `json:"current"`     // this build, without a leading v
	Latest      string `json:"latest"`      // the latest release
	Newer       bool   `json:"newer"`       // the latest release is newer than this build
	Installable bool   `json:"installable"` // newer, and it has a file for this platform
	Page        string `json:"page"`        // the release page, for platforms without a file
}

// Updater checks and downloads updates for one platform. New fills it with
// the defaults; tests point Manifest and Releases at a local server.
type Updater struct {
	Version  string // the running build (version.Version)
	Platform string // key in latest.json "files"; "" or unknown: link only
	Manifest string // latest.json address
	Releases string // start of release file addresses (ReleasesURL)
	Client   *http.Client
	Dir      string // where downloads land
}

// New is an Updater for this build on platform (Windows, AndroidArm64,
// Arch, or anything else for a link-only platform), downloading into the user's cache
// directory (adrop/update).
func New(platform string) Updater {
	dir, err := os.UserCacheDir()
	if err != nil {
		dir = os.TempDir()
	}
	return Updater{
		Version:  version.Version,
		Platform: platform,
		Manifest: ManifestURL,
		Releases: ReleasesURL,
		// Bounds a download that stalls; the caller's context still cancels.
		Client: &http.Client{Timeout: 30 * time.Minute},
		Dir:    filepath.Join(dir, "adrop", "update"),
	}
}

// Check reads latest.json and compares it with this build.
func (u Updater) Check(ctx context.Context) (Result, error) {
	m, err := u.fetch(ctx)
	if err != nil {
		return Result{}, err
	}
	return u.result(m), nil
}

func (u Updater) result(m Manifest) Result {
	newer := m.Code > version.Code(u.Version)
	f, ok := m.Files[u.Platform]
	return Result{
		Current:     version.Shown(u.Version),
		Latest:      version.Shown(m.Version),
		Newer:       newer,
		Installable: newer && ok && f.File != "",
		Page:        PageURL,
	}
}

// Download fetches this platform's file of the latest release into Dir and
// returns its path, the release version and the file's SHA-256 (lowercase
// hex, as latest.json names it). The file appears under its own
// name only after its SHA-256 matched latest.json; until then it is
// <name>.part, removed on any failure. It fails unless the release is
// installable here (Check).
func (u Updater) Download(ctx context.Context) (path, ver, sum string, err error) {
	m, err := u.fetch(ctx)
	if err != nil {
		return "", "", "", err
	}
	r := u.result(m)
	if !r.Newer {
		return "", "", "", fmt.Errorf("%s is the latest version", r.Current)
	}
	if !r.Installable {
		return "", "", "", fmt.Errorf("release %s has no file for %q: see %s", r.Latest, u.Platform, PageURL)
	}
	f := m.Files[u.Platform]
	sum = f.SHA256
	// The version and the name come from the network and become a URL and a
	// path: plain names only.
	if !safeName.MatchString(m.Version) || strings.Contains(m.Version, "..") ||
		!safeName.MatchString(f.File) || strings.Contains(f.File, "..") {
		return "", "", "", errors.New("latest.json names a bad file")
	}
	if !hexSHA256.MatchString(sum) {
		return "", "", "", errors.New("latest.json has a bad sha256")
	}
	if err := os.MkdirAll(u.Dir, 0o700); err != nil {
		return "", "", "", err
	}
	resp, err := u.get(ctx, u.Releases+"v"+m.Version+"/"+f.File)
	if err != nil {
		return "", "", "", err
	}
	defer resp.Body.Close()
	if resp.ContentLength > maxSize {
		return "", "", "", fmt.Errorf("%s is too large (%d bytes)", f.File, resp.ContentLength)
	}

	path = filepath.Join(u.Dir, f.File)
	part := path + ".part"
	out, err := os.OpenFile(part, os.O_CREATE|os.O_TRUNC|os.O_WRONLY, 0o600)
	if err != nil {
		return "", "", "", err
	}
	h := sha256.New()
	n, err := io.Copy(io.MultiWriter(out, h), io.LimitReader(resp.Body, maxSize+1))
	if cerr := out.Close(); err == nil {
		err = cerr
	}
	if err == nil && n > maxSize {
		err = fmt.Errorf("%s is too large", f.File)
	}
	if got := hex.EncodeToString(h.Sum(nil)); err == nil && got != sum {
		err = fmt.Errorf("%s does not match latest.json (sha256 %s)", f.File, got)
	}
	if err == nil {
		err = os.Rename(part, path)
	}
	if err != nil {
		os.Remove(part)
		return "", "", "", err
	}
	return path, version.Shown(m.Version), sum, nil
}

func (u Updater) client() *http.Client {
	if u.Client != nil {
		return u.Client
	}
	return http.DefaultClient
}

func (u Updater) get(ctx context.Context, url string) (*http.Response, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, url, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", "adrop")
	resp, err := u.client().Do(req)
	if err != nil {
		return nil, err
	}
	if resp.StatusCode != http.StatusOK {
		resp.Body.Close()
		return nil, &httpError{url: url, code: resp.StatusCode}
	}
	return resp, nil
}

type httpError struct {
	url  string
	code int
}

func (e *httpError) Error() string { return fmt.Sprintf("%s: HTTP %d", e.url, e.code) }

// ErrNoRelease: latest.json is not there, so no release has been published
// yet (GitHub answers 404 for releases/latest of a repository without one).
var ErrNoRelease = errors.New("no release has been published yet")

// InDir reports whether path is a file directly inside dir (the client's
// check that the installer the daemon names is the one in the update cache,
// not whatever a process answering on the IPC port would have it start).
// Windows paths compare without regard to case.
func InDir(path, dir string) bool {
	if path == "" || dir == "" || !filepath.IsAbs(path) {
		return false
	}
	got, want := filepath.Clean(filepath.Dir(path)), filepath.Clean(dir)
	if filepath.Separator == '\\' {
		return strings.EqualFold(got, want)
	}
	return got == want
}

// fetch reads latest.json.
func (u Updater) fetch(ctx context.Context) (Manifest, error) {
	resp, err := u.get(ctx, u.Manifest)
	var he *httpError
	if errors.As(err, &he) && he.code == http.StatusNotFound {
		return Manifest{}, ErrNoRelease
	}
	if err != nil {
		return Manifest{}, err
	}
	defer resp.Body.Close()
	var m Manifest
	if err := json.NewDecoder(io.LimitReader(resp.Body, maxManifest)).Decode(&m); err != nil {
		return Manifest{}, fmt.Errorf("latest.json: %w", err)
	}
	if m.Version == "" {
		return Manifest{}, errors.New("latest.json: no version")
	}
	return m, nil
}
