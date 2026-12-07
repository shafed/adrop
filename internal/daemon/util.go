package daemon

import (
	"crypto/tls"
	"fmt"
	"os"
	"path"
	"path/filepath"
	"runtime"
	"strings"

	"github.com/shafed/adrop/internal/transport"
)

// peerFP returns the pinned fingerprint of a handshaken TLS peer.
func peerFP(conn *tls.Conn) (string, error) {
	return transport.PeerFingerprint(conn)
}

// sanitizeName strips any path components and rejects traversal, leaving only
// a safe base file name. Empty/odd names fall back to "file". On Windows the
// name is also made creatable there (see windowsName).
func sanitizeName(name string) string {
	return sanitizeNameFor(name, runtime.GOOS == "windows")
}

func sanitizeNameFor(name string, windows bool) string {
	if windows {
		name = strings.ReplaceAll(name, `\`, "/")
	}
	name = path.Base(path.Clean("/" + name))
	name = strings.TrimLeft(name, "/")
	if name == "" || name == "." || name == ".." {
		return "file"
	}
	if windows {
		if name = windowsName(name); name == "" {
			return "file"
		}
	}
	return name
}

// localRelPath checks a received rel_path (see validRelPath) and, on Windows,
// maps each of its components with windowsName. The result is slash-separated.
func localRelPath(rel string) (string, error) {
	return localRelPathFor(rel, runtime.GOOS == "windows")
}

func localRelPathFor(rel string, windows bool) (string, error) {
	if !validRelPath(rel) {
		return "", fmt.Errorf("unsafe rel_path %q", rel)
	}
	if !windows {
		return rel, nil
	}
	parts := strings.Split(rel, "/")
	for i, p := range parts {
		if parts[i] = windowsName(p); parts[i] == "" {
			parts[i] = "_"
		}
	}
	rel = strings.Join(parts, "/")
	if !filepath.IsLocal(filepath.FromSlash(rel)) {
		return "", fmt.Errorf("unsafe rel_path %q", rel)
	}
	return rel, nil
}

// windowsName maps one path component that is legal on Linux and Android to
// one Windows can create as an ordinary file: control characters and
// <>:"/\|?* become '_' (':' would address an NTFS stream), trailing dots and
// spaces go (Windows drops them), and a reserved device name such as CON or
// nul.txt gets a '_' prefix. It may return "".
func windowsName(s string) string {
	s = strings.Map(func(r rune) rune {
		if r < 0x20 || strings.ContainsRune(`<>:"/\|?*`, r) {
			return '_'
		}
		return r
	}, s)
	s = strings.TrimRight(s, ". ")
	if isReservedWindowsName(s) {
		s = "_" + s
	}
	return s
}

// isReservedWindowsName reports whether Windows opens a device for name: the
// part before the first '.', without trailing spaces, is CON, PRN, AUX, NUL,
// CONIN$, CONOUT$, or COM/LPT followed by a digit or a superscript 1-3.
func isReservedWindowsName(name string) bool {
	base, _, _ := strings.Cut(name, ".")
	base = strings.ToUpper(strings.TrimRight(base, " "))
	switch base {
	case "CON", "PRN", "AUX", "NUL", "CONIN$", "CONOUT$":
		return true
	}
	if len(base) >= 4 && (strings.HasPrefix(base, "COM") || strings.HasPrefix(base, "LPT")) {
		switch base[3:] {
		case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "¹", "²", "³":
			return true
		}
	}
	return false
}

// uniquePath returns a path in dir for name that does not collide with an
// existing file, auto-renaming "file.pdf" -> "file (1).pdf" and so on.
// It never overwrites and never prompts (per SPEC §7).
func uniquePath(dir, name string) string {
	return uniquePathExcept(dir, name, nil)
}

// uniquePathExcept is uniquePath with an extra veto: a candidate is skipped
// when taken reports it claimed by something the file system doesn't show —
// an in-flight transfer streaming into its .adrop-part sibling.
func uniquePathExcept(dir, name string, taken func(candidate string) bool) string {
	free := func(candidate string) bool {
		if exists(candidate) {
			return false
		}
		return taken == nil || !taken(candidate)
	}
	candidate := filepath.Join(dir, name)
	if free(candidate) {
		return candidate
	}
	ext := filepath.Ext(name)
	stem := strings.TrimSuffix(name, ext)
	for i := 1; ; i++ {
		c := filepath.Join(dir, fmt.Sprintf("%s (%d)%s", stem, i, ext))
		if free(c) {
			return c
		}
	}
}

func exists(p string) bool {
	_, err := os.Stat(p)
	return err == nil
}
