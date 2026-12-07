package main

import (
	"fmt"
	"io"
	"os"

	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/update"
)

// clientPlatform is this machine's update platform (update.Host.Platform:
// Windows, Arch for the Arch package, else link-only). A variable for tests.
var clientPlatform = func() string { return update.ThisHost().Platform() }

// installs reports whether this client installs updates on platform: the
// Windows installer, the Arch package. Elsewhere it prints the release page.
func installs(platform string) bool {
	return platform == update.Windows || platform == update.Arch
}

// runUpdate is `adrop update` (check the latest release through the daemon)
// and `adrop update install` (Windows: download it through the daemon, start
// the installer and exit; Arch package: download it through the daemon,
// install it with pkexec and restart the daemon; elsewhere: print the release
// page).
func runUpdate(args []string) error {
	switch {
	case len(args) == 0:
		return updateCheck(os.Stdout)
	case len(args) == 1 && args[0] == "install":
		return updateInstall(os.Stdout)
	}
	return fmt.Errorf("usage: adrop update [install]")
}

func updateCheck(w io.Writer) error {
	var info *ipc.UpdateInfo
	err := roundtrip(ipc.Request{Cmd: ipc.CmdUpdateCheck}, func(r ipc.Response) {
		if r.Update != nil {
			info = r.Update
		}
	})
	if err != nil {
		return err
	}
	if info == nil {
		return fmt.Errorf("the daemon did not answer the update check (an older daemon?)")
	}
	fmt.Fprintf(w, "installed: %s\n", info.Current)
	fmt.Fprintf(w, "latest:    %s\n", info.Latest)
	switch {
	case !info.Newer:
		fmt.Fprintln(w, "up to date")
	case info.Installable && installs(clientPlatform()):
		fmt.Fprintln(w, "an update is available: adrop update install")
	default:
		fmt.Fprintf(w, "an update is available: %s\n", info.Page)
	}
	return nil
}

func updateInstall(w io.Writer) error {
	platform := clientPlatform()
	if !installs(platform) {
		fmt.Fprintf(w, "download the update from %s\n", update.PageURL)
		return nil
	}
	var info *ipc.UpdateInfo
	err := roundtrip(ipc.Request{Cmd: ipc.CmdUpdateDownload}, func(r ipc.Response) {
		if r.Update != nil {
			info = r.Update
		}
	})
	if err != nil {
		return err
	}
	if info == nil || info.Path == "" {
		return fmt.Errorf("the daemon did not return the installer")
	}
	// Only the installer in the update cache: the answer comes over a local
	// port, and a process holding it must not choose what this one starts.
	if dir := update.New(platform).Dir; !update.InDir(info.Path, dir) {
		return fmt.Errorf("the daemon named an installer outside %s: %s", dir, info.Path)
	}
	if platform == update.Arch {
		// pacman -U as root through pkexec, then the daemon restarts as the
		// new version; this process has nothing left to replace.
		fmt.Fprintf(w, "installing %s: pkexec asks for the administrator password\n", info.Latest)
		if err := installPackage(info.Path, info.SHA256); err != nil {
			return err
		}
		fmt.Fprintf(w, "installed %s and restarted the daemon (systemctl --user try-restart adrop); reopen the window if it is open\n", info.Latest)
		return nil
	}
	fmt.Fprintf(w, "installing %s\n", info.Latest)
	// The installer stops the daemon and this window, replaces the files and
	// starts them again (/relaunch); this process must be gone by then.
	return startInstaller(info.Path)
}
