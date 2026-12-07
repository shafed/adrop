package daemon

import (
	"context"
	"errors"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"
)

// A send the user cancels while the LAN dial recovers ends as cancelled, not
// as "unreachable": that one would be woken for and queued.
func TestCancelledDialIsNotUnreachable(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	a := newTestDaemon(t, ctx, "a")
	b := newTestDaemon(t, ctx, "b")
	pair(t, a, b)
	a.store.UpdateAddr(b.store.Fingerprint(), "127.0.0.1:1")
	dctx, dcancel := context.WithCancel(ctx)
	time.AfterFunc(300*time.Millisecond, dcancel)
	_, _, err := a.d.dialPeer(dctx, "b")
	var ue *unreachableError
	if !errors.Is(err, context.Canceled) || errors.As(err, &ue) {
		t.Fatalf("dial cancelled during the LAN recovery: %v", err)
	}
}

// With several files each progress line also says which file of how many and
// how far the whole send is, by bytes, so one bar can show it.
func TestMultiFileProgressCountsTheWholeSend(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	a := newTestDaemon(t, ctx, "a")
	b := newTestDaemon(t, ctx, "b")
	pair(t, a, b)
	dir := t.TempDir()
	var paths []string
	for _, f := range []struct {
		name string
		size int
	}{{"one.bin", 300 * 1024}, {"two.bin", 100 * 1024}} {
		p := filepath.Join(dir, f.name)
		mustWrite(t, p, randomBytes(t, f.size))
		paths = append(paths, p)
	}
	var lines []string
	if err := a.d.SendFiles(ctx, "b", paths, func(l string) { lines = append(lines, l) }); err != nil {
		t.Fatal(err)
	}
	var pct []string
	for _, l := range lines {
		if strings.HasSuffix(l, "%") {
			pct = append(pct, l)
		}
	}
	if len(pct) == 0 {
		t.Fatalf("no progress lines: %q", lines)
	}
	if !slices.Contains(pct, "one.bin: 100% · 1/2 · 75%") || pct[len(pct)-1] != "two.bin: 100% · 2/2 · 100%" {
		t.Fatalf("progress lines %q", pct)
	}
}
