package update

import (
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
)

// PackagedExe is where the Arch package (packaging/arch) puts adrop;
// adrop-daemon there is a symlink to it.
const PackagedExe = "/usr/bin/adrop"

// pacman is the Arch package manager, by its absolute path: the ownership
// check does not run whatever comes first on PATH.
const pacman = "/usr/bin/pacman"

// Host is what decides this machine's platform key: the OS, and on Linux
// whether adrop runs from the Arch package with a way to install the next
// one. ThisHost fills it; tests set every field.
type Host struct {
	GOOS      string
	OSRelease string                       // text of /etc/os-release
	Exe       string                       // the running binary, symlinks resolved
	LookPath  func(string) (string, error) // exec.LookPath
	Owned     func(path string) bool       // pacman knows path (pacman -Qo)
}

// ThisHost describes the running process.
func ThisHost() Host {
	osr, _ := os.ReadFile("/etc/os-release")
	exe, err := os.Executable()
	if err == nil {
		exe, err = filepath.EvalSymlinks(exe)
	}
	if err != nil {
		exe = ""
	}
	return Host{
		GOOS:      runtime.GOOS,
		OSRelease: string(osr),
		Exe:       exe,
		LookPath:  exec.LookPath,
		Owned:     pacmanOwns,
	}
}

func pacmanOwns(path string) bool {
	return exec.Command(pacman, "-Qo", "--", path).Run() == nil
}

// Platform is the key of this machine's file in latest.json "files":
// Windows; Arch when adrop is the pacman-owned /usr/bin/adrop on Arch (or a
// derivative) and pkexec is there to install the package as root; else the
// OS name, which matches no file — the update is a link to the release page
// (an install from `make install` in ~/.local stays link-only). The cheap
// checks go first: pacman runs only on an Arch system with the binary in
// place.
func (h Host) Platform() string {
	switch h.GOOS {
	case "windows":
		return Windows
	case "linux":
		if IsArch(h.OSRelease) && h.Exe == PackagedExe && h.LookPath != nil && h.Owned != nil {
			if _, err := h.LookPath("pkexec"); err == nil && h.Owned(h.Exe) {
				return Arch
			}
		}
	}
	return h.GOOS
}

// IsArch reports whether /etc/os-release names Arch Linux, in ID or ID_LIKE
// (Manjaro, EndeavourOS and the like say ID_LIKE=arch).
func IsArch(osRelease string) bool {
	for _, line := range strings.Split(osRelease, "\n") {
		k, v, ok := strings.Cut(strings.TrimSpace(line), "=")
		if !ok || (k != "ID" && k != "ID_LIKE") {
			continue
		}
		for _, id := range strings.Fields(strings.ToLower(strings.Trim(v, `"'`))) {
			if id == "arch" {
				return true
			}
		}
	}
	return false
}
