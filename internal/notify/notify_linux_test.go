//go:build !windows

package notify

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

// A body that starts with '-' is text, not an option: notify-send must get it
// after "--", or "--version" prints a version and "-w" blocks the receiver.
func TestSendPassesTextAfterDoubleDash(t *testing.T) {
	dir := t.TempDir()
	out := filepath.Join(dir, "args")
	script := "#!/bin/sh\nfor a in \"$@\"; do printf '%s\\n' \"$a\"; done > " + out + "\n"
	if err := os.WriteFile(filepath.Join(dir, "notify-send"), []byte(script), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", dir)

	if err := Send(context.Background(), "-summary", "--version"); err != nil {
		t.Fatalf("Send: %v", err)
	}
	got, err := os.ReadFile(out)
	if err != nil {
		t.Fatal(err)
	}
	args := strings.Split(strings.TrimSuffix(string(got), "\n"), "\n")
	n := len(args)
	if n < 3 || args[n-3] != "--" || args[n-2] != "-summary" || args[n-1] != "--version" {
		t.Fatalf("notify-send args = %q, want ... -- -summary --version", args)
	}
}
