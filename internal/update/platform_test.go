package update

import (
	"errors"
	"runtime"
	"testing"
)

const archRelease = `NAME="Arch Linux"
PRETTY_NAME="Arch Linux"
ID=arch
BUILD_ID=rolling
`

func TestIsArch(t *testing.T) {
	for text, want := range map[string]bool{
		archRelease:                             true,
		"ID=manjaro\nID_LIKE=arch\n":            true,
		"ID=endeavouros\nID_LIKE=\"arch\"\n":    true,
		"ID='cachyos'\nID_LIKE='Arch'\n":        true,
		"ID=garuda\nID_LIKE=\"arch archlinux\"": true,
		"  ID=arch  ":                           true,
		"ID=debian\n":                           false,
		"ID=ubuntu\nID_LIKE=debian\n":           false,
		"ID=archlinux\n":                        false,
		"NAME=arch\n":                           false,
		"# ID=arch\n":                           false,
		"":                                      false,
	} {
		if got := IsArch(text); got != want {
			t.Errorf("IsArch(%q) = %v, want %v", text, got, want)
		}
	}
}

// host is an Arch host running the packaged adrop with pkexec; each case
// takes one condition away.
func host() Host {
	return Host{
		GOOS:      "linux",
		OSRelease: archRelease,
		Exe:       PackagedExe,
		LookPath: func(name string) (string, error) {
			if name == "pkexec" {
				return "/usr/bin/pkexec", nil
			}
			return "", errors.New("not found")
		},
		Owned: func(path string) bool { return path == PackagedExe },
	}
}

func TestHostPlatform(t *testing.T) {
	noPath := func(string) (string, error) { return "", errors.New("not found") }
	for _, tc := range []struct {
		name      string
		change    func(*Host)
		want      string
		askPacman bool
	}{
		{"arch package", func(*Host) {}, Arch, true},
		{"arch derivative", func(h *Host) { h.OSRelease = "ID=manjaro\nID_LIKE=arch\n" }, Arch, true},
		{"windows", func(h *Host) { h.GOOS = "windows"; h.OSRelease = "" }, Windows, false},
		{"darwin", func(h *Host) { h.GOOS = "darwin" }, "darwin", false},
		{"debian", func(h *Host) { h.OSRelease = "ID=debian\n" }, "linux", false},
		{"no os-release", func(h *Host) { h.OSRelease = "" }, "linux", false},
		{"make install in ~/.local", func(h *Host) { h.Exe = "/home/u/.local/bin/adrop" }, "linux", false},
		{"unresolved exe", func(h *Host) { h.Exe = "" }, "linux", false},
		{"no pkexec", func(h *Host) { h.LookPath = noPath }, "linux", false},
		{"not pacman's", func(h *Host) { h.Owned = func(string) bool { return false } }, "linux", true},
		{"no owned check", func(h *Host) { h.Owned = nil }, "linux", false},
		{"no lookPath", func(h *Host) { h.LookPath = nil }, "linux", false},
	} {
		t.Run(tc.name, func(t *testing.T) {
			h := host()
			tc.change(&h)
			asked := false
			if h.Owned != nil {
				inner := h.Owned
				h.Owned = func(p string) bool { asked = true; return inner(p) }
			}
			if got := h.Platform(); got != tc.want {
				t.Errorf("Platform() = %q, want %q", got, tc.want)
			}
			// pacman runs only when everything cheaper already says Arch.
			if asked != tc.askPacman {
				t.Errorf("asked pacman: %v, want %v", asked, tc.askPacman)
			}
		})
	}
}

// TestThisHost: the test binary is not /usr/bin/adrop, so this host is
// never Arch-installable, whatever the distribution.
func TestThisHost(t *testing.T) {
	h := ThisHost()
	if h.GOOS != runtime.GOOS || h.Exe == "" || h.LookPath == nil || h.Owned == nil {
		t.Fatalf("%+v", h)
	}
	want := runtime.GOOS
	if want == "windows" {
		want = Windows
	}
	if got := h.Platform(); got != want {
		t.Errorf("Platform() = %q, want %q", got, want)
	}
}
