package core

import (
	"context"
	"errors"
	"time"

	"github.com/shafed/adrop/internal/update"
)

// newUpdater builds the phone's updater; tests point it at a local server.
var newUpdater = func() update.Updater { return update.New(update.AndroidArm64) }

// UpdateCheck compares this build (the version scripts/build-core.sh put
// into the core, the same as the APK's) with the latest release and returns
// update.Result as JSON: current, latest, newer, installable, page. It goes
// to the network only when called: the user tapped the button.
func UpdateCheck() (string, error) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	r, err := newUpdater().Check(ctx)
	if err != nil {
		return "", err
	}
	return asJSON(r), nil
}

// UpdateDownload downloads the APK of the latest release into dir (the app's
// cache) and returns its path once its SHA-256 matched latest.json; the app
// installs it through PackageInstaller.
func UpdateDownload(dir string) (string, error) {
	if dir == "" {
		return "", errors.New("core: no download dir")
	}
	u := newUpdater()
	u.Dir = dir
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Minute)
	defer cancel()
	path, _, _, err := u.Download(ctx)
	return path, err
}
