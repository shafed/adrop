package daemon

import (
	"context"
	"errors"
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
