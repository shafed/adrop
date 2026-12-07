package daemon

import (
	"context"
	"strings"
	"sync"
	"testing"
)

// A clipboard that waits in the queue keeps its MIME type: an image queued
// for an unreachable device must not arrive labelled text/plain.
func TestQueuedClipboardKeepsMIME(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	pc := newTestDaemonWith(t, ctx, "pc", func(o *Options) { o.QueueUnreachable = true })
	var mu sync.Mutex
	var gotMIME string
	phone := newTestDaemonWith(t, ctx, "phone", func(o *Options) {
		o.ClipboardSet = func(_ context.Context, _ []byte, mime string) error {
			mu.Lock()
			gotMIME = mime
			mu.Unlock()
			return nil
		}
	})
	pair(t, pc, phone)

	fp := phone.store.Fingerprint()
	good, _ := pc.store.Lookup(fp)
	pc.store.UpdateAddr(fp, "127.0.0.1:1") // nothing listens: the send is queued

	png := []byte("\x89PNG\r\n\x1a\nnot really")
	msg, err := pc.d.SendClipboardAnywhere(ctx, "phone", png, "image/png", nil)
	if err != nil || !strings.HasPrefix(msg, "queued") {
		t.Fatalf("send to unreachable phone: %q %v, want it queued", msg, err)
	}

	pc.store.UpdateAddr(fp, good.Addr)
	pc.d.retryQueue(ctx)
	if q := pc.d.Queue(); len(q) != 0 {
		t.Fatalf("queue still holds %d item(s) after retry", len(q))
	}
	mu.Lock()
	defer mu.Unlock()
	if gotMIME != "image/png" {
		t.Fatalf("queued clipboard arrived as %q, want image/png", gotMIME)
	}
}
