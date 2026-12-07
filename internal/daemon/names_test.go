package daemon

import (
	"path/filepath"
	"runtime"
	"testing"
)

// Received names are made creatable on Windows: no reserved device names, no
// ':' (an NTFS stream), none of <>"|?*, no trailing dots or spaces.
func TestSanitizeNameWindows(t *testing.T) {
	cases := map[string]string{
		"photo.jpg":      "photo.jpg",
		"CON":            "_CON",
		"nul.txt":        "_nul.txt",
		"COM1.tar.gz":    "_COM1.tar.gz",
		"lpt9":           "_lpt9",
		"CON .txt":       "_CON .txt",
		"conin$":         "_conin$",
		"control.txt":    "control.txt",
		"IMG 12:30.jpg":  "IMG 12_30.jpg",
		"C:evil":         "C_evil",
		"a?b*.txt":       "a_b_.txt",
		`x<y>z"|.txt`:    "x_y_z__.txt",
		"tab\there":      "tab_here",
		"report. ":       "report",
		`dir\file.txt`:   "file.txt",
		"../../etc/x":    "x",
		"...":            "file",
		"":               "file",
		"Иван Петров.md": "Иван Петров.md",
	}
	for in, want := range cases {
		got := sanitizeNameFor(in, true)
		if got != want {
			t.Errorf("sanitizeNameFor(%q, windows) = %q, want %q", in, got, want)
		}
		if runtime.GOOS == "windows" && !filepath.IsLocal(got) {
			t.Errorf("sanitizeNameFor(%q) = %q is not a local name on Windows", in, got)
		}
	}
	// Elsewhere these names are fine and stay as they are.
	for _, in := range []string{"CON", "IMG 12:30.jpg", "a?b*.txt", "report. "} {
		if got := sanitizeNameFor(in, false); got != in {
			t.Errorf("sanitizeNameFor(%q, other) = %q, want it unchanged", in, got)
		}
	}
}

func TestLocalRelPathWindows(t *testing.T) {
	cases := map[string]string{
		"dir/a.txt":   "dir/a.txt",
		"dir/CON":     "dir/_CON",
		"a/nul.txt":   "a/_nul.txt",
		"dir./x":      "dir/x",
		"dir /x":      "dir/x",
		"a/b?.txt":    "a/b_.txt",
		"a/.../b.txt": "a/_/b.txt",
	}
	for in, want := range cases {
		got, err := localRelPathFor(in, true)
		if err != nil || got != want {
			t.Errorf("localRelPathFor(%q, windows) = %q, %v; want %q", in, got, err, want)
		}
		if runtime.GOOS == "windows" && !filepath.IsLocal(filepath.FromSlash(got)) {
			t.Errorf("localRelPathFor(%q) = %q is not local on Windows", in, got)
		}
	}
	for _, in := range []string{"", "../x", "a/../b", "a//b", "/abs", "a/./b", "a\x00b"} {
		if got, err := localRelPathFor(in, true); err == nil {
			t.Errorf("localRelPathFor(%q, windows) = %q, want an error", in, got)
		}
	}
	if got, err := localRelPathFor("dir/CON", false); err != nil || got != "dir/CON" {
		t.Errorf("localRelPathFor(dir/CON, other) = %q, %v; want it unchanged", got, err)
	}
}
