package daemon

import (
	"context"
	"fmt"
	"time"

	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/update"
	"github.com/shafed/adrop/internal/version"
)

// checkTimeout bounds reading latest.json; a download is bounded by the
// client's connection and the updater's own client timeout.
const checkTimeout = 30 * time.Second

// updatePlatform is this machine's key in latest.json "files"
// (update.Host.Platform): Windows, Arch for the daemon of the Arch package,
// else the OS name, which matches no file — the check offers the release
// page.
func updatePlatform() string { return update.ThisHost().Platform() }

// downloads reports whether the client installs what the daemon downloads
// for platform: the Windows installer, the Arch package.
func downloads(platform string) bool {
	return platform == update.Windows || platform == update.Arch
}

// UpdateCheck compares the daemon's build with the latest release. It goes
// to the network only when called (the user asked).
func (d *Daemon) UpdateCheck(ctx context.Context) (ipc.UpdateInfo, error) {
	ctx, cancel := context.WithTimeout(ctx, checkTimeout)
	defer cancel()
	r, err := d.updater.Check(ctx)
	if err != nil {
		return ipc.UpdateInfo{}, fmt.Errorf("update check: %w", err)
	}
	return updateInfo(r), nil
}

// UpdateDownload downloads and verifies the installer (Windows) or the
// package (Arch) of the latest release and returns its path; the client
// installs it — the daemon is one of the files it replaces. Other platforms
// have nothing to download.
func (d *Daemon) UpdateDownload(ctx context.Context) (ipc.UpdateInfo, error) {
	if !downloads(d.updater.Platform) {
		return ipc.UpdateInfo{}, fmt.Errorf("updates install here from the release page: %s", update.PageURL)
	}
	path, ver, sum, err := d.updater.Download(ctx)
	if err != nil {
		return ipc.UpdateInfo{}, fmt.Errorf("update download: %w", err)
	}
	d.logger.Printf("update %s downloaded to %s", ver, path)
	return ipc.UpdateInfo{
		Current:     version.Shown(d.updater.Version),
		Latest:      ver,
		Newer:       true,
		Installable: true,
		Page:        update.PageURL,
		Path:        path,
		SHA256:      sum,
	}, nil
}

func updateInfo(r update.Result) ipc.UpdateInfo {
	return ipc.UpdateInfo{
		Current:     r.Current,
		Latest:      r.Latest,
		Newer:       r.Newer,
		Installable: r.Installable,
		Page:        r.Page,
	}
}
