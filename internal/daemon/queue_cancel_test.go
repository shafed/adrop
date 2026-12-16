package daemon

import (
	"context"
	"errors"
	"io"
	"net"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

const testSendID = "9ac9f5d48562a00361a7d488e0835de4"

func TestCancelActiveFileSendDoesNotQueue(t *testing.T) {
	ctx, stop := context.WithCancel(context.Background())
	defer stop()
	a := newTestDaemonWith(t, ctx, "sender", func(o *Options) { o.QueueUnreachable = true })
	b := newTestDaemon(t, ctx, "receiver")
	pair(t, a, b)
	src := filepath.Join(t.TempDir(), "cancelled.bin")
	mustWrite(t, src, randomBytes(t, 512*1024))
	var cancelErr error
	_, err := a.d.SendFilesOrQueueID(ctx, testSendID, "receiver", []string{src}, func(line string) {
		if strings.HasSuffix(line, "%") {
			cancelErr = a.d.Unqueue(testSendID)
		}
	})
	if cancelErr != nil || !errors.Is(err, ErrSendCancelled) {
		t.Fatalf("cancel = %v; send = %v", cancelErr, err)
	}
	if len(a.d.Queue()) != 0 {
		t.Fatal("canceled transfer entered the outbox")
	}
	if _, err := os.Stat(filepath.Join(b.download, "cancelled.bin")); !os.IsNotExist(err) {
		t.Fatalf("receiver should not have a completed file: %v", err)
	}
}

func TestQueueRetryDoesNotUseCancelledSnapshot(t *testing.T) {
	ctx, stop := context.WithCancel(context.Background())
	defer stop()
	a := newTestDaemon(t, ctx, "sender")
	b := newTestDaemon(t, ctx, "receiver")
	pair(t, a, b)
	src := filepath.Join(t.TempDir(), "cancelled.txt")
	mustWrite(t, src, []byte("must not arrive"))
	it, err := a.d.enqueue(ctx, queued{Paths: []string{src}, Peer: b.store.Fingerprint(), Name: "receiver"})
	if err != nil {
		t.Fatal(err)
	}
	if err := a.d.Unqueue(it.ID); err != nil {
		t.Fatal(err)
	}
	a.d.retryQueuedSend(ctx, it)
	if _, err := os.Stat(filepath.Join(b.download, "cancelled.txt")); !os.IsNotExist(err) {
		t.Fatalf("a stale queue snapshot sent a canceled item: %v", err)
	}
}

func TestNetworkChangedRetriesQueueNow(t *testing.T) {
	ctx, stop := context.WithCancel(context.Background())
	defer stop()
	a := newTestDaemonWith(t, ctx, "phone", func(o *Options) { o.QueueUnreachable = true })
	b := newTestDaemon(t, ctx, "pc")
	pair(t, a, b)
	peer, _ := a.store.Lookup("pc")
	a.store.UpdateAddr(peer.Fingerprint, "127.0.0.1:1")
	a.d.startQueue(ctx)
	src := filepath.Join(t.TempDir(), "later.txt")
	mustWrite(t, src, []byte("send on reconnect"))
	reason, err := a.d.SendFilesOrQueueID(ctx, testSendID, "pc", []string{src}, nil)
	if err != nil || reason == "" {
		t.Fatalf("queue: %q, %v", reason, err)
	}
	if q := a.d.Queue(); len(q) != 1 || q[0].ID != testSendID {
		t.Fatalf("initial queue: %+v", q)
	}
	a.store.UpdateAddr(peer.Fingerprint, peer.Addr)
	events, unsubscribe := a.d.Subscribe()
	defer unsubscribe()
	a.d.NetworkChanged()
	timeout := time.After(4 * time.Second)
	for {
		select {
		case e := <-events:
			if e.Kind == "queue-sent" {
				got, err := os.ReadFile(filepath.Join(b.download, "later.txt"))
				if string(got) != "send on reconnect" || err != nil || len(a.d.Queue()) != 0 {
					t.Fatalf("received %q, %v; queue %+v", got, err, a.d.Queue())
				}
				return
			}
		case <-timeout:
			t.Fatal("waited for the timer instead of retrying on the network event")
		}
	}
}

func TestCancelUnblocksConnectionIO(t *testing.T) {
	local, remote := net.Pipe()
	defer local.Close()
	defer remote.Close()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	defer stopConnOnCancel(ctx, local)()
	result := make(chan error, 1)
	go func() { _, err := io.ReadFull(local, make([]byte, 1)); result <- err }()
	cancel()
	select {
	case err := <-result:
		var netErr net.Error
		if !errors.As(err, &netErr) || !netErr.Timeout() {
			t.Fatalf("stalled read was not interrupted by a deadline: %v", err)
		}
	case <-time.After(time.Second):
		t.Fatal("stalled read did not stop on cancellation")
	}
}

func TestCancelQueuedSendDuringRetry(t *testing.T) {
	ctx, stop := context.WithCancel(context.Background())
	defer stop()
	a := newTestDaemon(t, ctx, "sender")
	b := newTestDaemon(t, ctx, "receiver")
	pair(t, a, b)
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	// Hold the TLS handshake open so the retry is definitely running when
	// the user removes it from the outbox.
	accepted := make(chan net.Conn, 1)
	go func() {
		c, _ := listener.Accept()
		accepted <- c
	}()
	a.store.UpdateAddr(b.store.Fingerprint(), listener.Addr().String())
	src := filepath.Join(t.TempDir(), "retry.txt")
	mustWrite(t, src, []byte("only if not cancelled"))
	it, err := a.d.enqueue(ctx, queued{Paths: []string{src}, Peer: b.store.Fingerprint(), Name: "receiver"})
	if err != nil {
		t.Fatal(err)
	}
	finished := make(chan struct{})
	go func() {
		a.d.retryQueuedSend(ctx, it)
		close(finished)
	}()
	select {
	case conn := <-accepted:
		if conn == nil {
			t.Fatal("retry never connected")
		}
		defer conn.Close()
	case <-time.After(2 * time.Second):
		t.Fatal("retry never started")
	}
	if err := a.d.Unqueue(it.ID); err != nil {
		t.Fatal(err)
	}
	select {
	case <-finished:
	case <-time.After(2 * time.Second):
		t.Fatal("a cancelled retry was still waiting for a handshake")
	}
	if q := a.d.Queue(); len(q) != 0 {
		t.Fatalf("cancelled retry came back: %+v", q)
	}
}
