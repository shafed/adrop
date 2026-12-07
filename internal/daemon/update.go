package daemon

import (
	"context"
	"fmt"
	"runtime"
	"time"

	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/update"
	"github.com/shafed/adrop/internal/version"
)

// checkTimeout bounds reading latest.json; a download is bounded by the
// client's connection and the updater's own client timeout.
const checkTimeout = 30 * time.Second

// updatePlatform is this OS's key in latest.json "files": an installer exists
// for Windows only; elsewhere the key matches nothing and the check offers the
// release page.
func updatePlatform() string {
	if runtime.GOOS == "windows" {
		return update.Windows
	}
	return runtime.GOOS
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

// UpdateDownload downloads and verifies the Windows installer of the latest
// release and returns its path; the client starts it. Other platforms have
// no installer to download.
func (d *Daemon) UpdateDownload(ctx context.Context) (ipc.UpdateInfo, error) {
	if d.updater.Platform != update.Windows {
		return ipc.UpdateInfo{}, fmt.Errorf("updates install here from the release page: %s", update.PageURL)
	}
	path, ver, err := d.updater.Download(ctx)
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
