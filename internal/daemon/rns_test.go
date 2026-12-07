package daemon

import (
	"context"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/shafed/adrop/internal/direct"
)

// startRnsd runs the reference Reticulum daemon as a local hub, or skips
// the test without it (ADROP_RNSD or rnsd on PATH; pip install rns).
func startRnsd(t *testing.T) string {
	t.Helper()
	bin := os.Getenv("ADROP_RNSD")
	if bin == "" {
		var err error
		if bin, err = exec.LookPath("rnsd"); err != nil {
			t.Skip("rnsd not found (set ADROP_RNSD or pip install rns)")
		}
	}
	port := freePort(t)
	dir := t.TempDir()
	cfg := fmt.Sprintf("[reticulum]\n  enable_transport = Yes\n  share_instance = No\n[interfaces]\n  [[hub]]\n    type = TCPServerInterface\n    enabled = yes\n    listen_ip = 127.0.0.1\n    listen_port = %d\n", port)
	if err := os.WriteFile(filepath.Join(dir, "config"), []byte(cfg), 0o600); err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(bin, "--config", dir)
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { cmd.Process.Kill(); cmd.Wait() })
	waitListening(t, "127.0.0.1", port)
	return net.JoinHostPort("127.0.0.1", strconv.Itoa(port))
}

// waitStamped waits until each daemon's announces carry their stamp: a hub
// on rns 1.6 forwards no other. The search takes a random while, seconds,
// longer under -race.
func waitStamped(t *testing.T, ds ...*testDaemon) {
	t.Helper()
	for _, td := range ds {
		node, _ := td.d.rnsState()
		select {
		case <-node.Stamped():
		case <-time.After(3 * time.Minute):
			t.Fatal("no announce stamp in 3 minutes")
		}
	}
}

func TestPingOverReticulumAfterLANPairing(t *testing.T) {
	hub := startRnsd(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	withRNS := func(o *Options) { o.Reticulum, o.RNSHubs = true, []string{hub} }
	a := newTestDaemonWith(t, ctx, "a", withRNS)
	b := newTestDaemonWith(t, ctx, "b", withRNS)
	a.d.startRNS(ctx)
	b.d.startRNS(ctx)
	waitStamped(t, a, b)

	// Pairing in the LAN carries the Reticulum keys in Hello.
	pair(t, a, b)
	devB, _ := a.store.Lookup("b")
	devA, _ := b.store.Lookup("a")
	if devB.RNS == "" || devB.RNS != b.d.rnsKey() || devA.RNS != a.d.rnsKey() {
		t.Fatalf("reticulum keys not exchanged: a has %q for b, b has %q for a", devB.RNS, devA.RNS)
	}

	pctx, pcancel := context.WithTimeout(ctx, 60*time.Second)
	defer pcancel()
	rtt, err := a.d.Ping(pctx, "b")
	if err != nil {
		t.Fatalf("ping over reticulum: %v", err)
	}
	t.Logf("ping a -> b over the hub: %v", rtt)
}

func TestSendFallsBackToDirectChannel(t *testing.T) {
	hub := startRnsd(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	withRNS := func(o *Options) { o.Reticulum, o.RNSHubs = true, []string{hub} }
	a := newTestDaemonWith(t, ctx, "a", withRNS)
	b := newTestDaemonWith(t, ctx, "b", withRNS)
	for _, td := range []*testDaemon{a, b} {
		td.d.directOpt = direct.Options{STUN: []string{}, Loopback: true}
		td.d.startRNS(ctx)
	}
	waitStamped(t, a, b)
	pair(t, a, b)

	// b is now "in another network": its LAN address no longer answers.
	a.store.UpdateAddr(b.store.Fingerprint(), "192.0.2.1:9")

	src := filepath.Join(t.TempDir(), "far.txt")
	if err := os.WriteFile(src, []byte("sent over a direct channel"), 0o644); err != nil {
		t.Fatal(err)
	}
	sctx, scancel := context.WithTimeout(ctx, 90*time.Second)
	defer scancel()
	start := time.Now()
	if err := a.d.SendFiles(sctx, "b", []string{src}, func(string) {}); err != nil {
		t.Fatalf("send: %v", err)
	}
	// The direct channel starts alongside the silent LAN address, not after
	// its timeout and the mDNS recovery (2026-12-07: 7 s on the phone).
	if took := time.Since(start); took >= 5*time.Second {
		t.Fatalf("send took %v: the direct channel waited for the LAN attempt", took)
	}
	t.Logf("sent over the direct channel in %v", time.Since(start))
	got, err := os.ReadFile(filepath.Join(b.download, "far.txt"))
	if err != nil || string(got) != "sent over a direct channel" {
		t.Fatalf("received %q: %v", got, err)
	}
}

func TestWithoutDirectChannelClipboardGoesThroughHubsAndFilesWait(t *testing.T) {
	hub := startRnsd(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	withRNS := func(o *Options) { o.Reticulum, o.RNSHubs = true, []string{hub} }
	a := newTestDaemonWith(t, ctx, "a", withRNS)
	b := newTestDaemonWith(t, ctx, "b", withRNS)
	for _, td := range []*testDaemon{a, b} {
		// Both behind strict NATs: no direct channel comes up.
		td.d.directOpt = direct.Options{STUN: []string{}, Timeout: time.Nanosecond}
		td.d.startRNS(ctx)
	}
	waitStamped(t, a, b)
	pair(t, a, b)
	realAddr, _ := a.store.Lookup("b")
	a.store.UpdateAddr(b.store.Fingerprint(), "192.0.2.1:9")

	sctx, scancel := context.WithTimeout(ctx, 90*time.Second)
	defer scancel()
	text := []byte(strings.Repeat("через хабы ", 40)) // several packets
	var stages []string
	how, err := a.d.SendClipboardAnywhere(sctx, "b", text, "text/plain", func(s string) { stages = append(stages, s) })
	if err != nil || !strings.Contains(how, "hubs") {
		t.Fatalf("clipboard: %q, %v", how, err)
	}
	// The sender sees where the send is while it waits.
	if !slices.Equal(stages, []string{"trying a direct channel", "sending through reticulum hubs"}) {
		t.Fatalf("stages %q", stages)
	}
	b.clipMu.Lock()
	got := string(b.clip)
	b.clipMu.Unlock()
	if got != string(text) {
		t.Fatalf("b's clipboard is %q", got)
	}

	src := filepath.Join(t.TempDir(), "later.txt")
	os.WriteFile(src, []byte("waited for a channel"), 0o644)
	reason, err := a.d.SendFilesOrQueue(sctx, "b", []string{src}, func(string) {})
	if err != nil || reason == "" {
		t.Fatalf("file was not queued: %q, %v", reason, err)
	}
	if q := a.d.Queue(); len(q) != 1 || q[0].Reason == "" {
		t.Fatalf("queue: %+v", q)
	}

	// One of them comes onto a network the other can reach.
	a.store.UpdateAddr(b.store.Fingerprint(), realAddr.Addr)
	a.d.kickQueue()
	deadline := time.Now().Add(30 * time.Second)
	for len(a.d.Queue()) > 0 {
		if time.Now().After(deadline) {
			t.Fatalf("queue never drained: %+v", a.d.Queue())
		}
		time.Sleep(100 * time.Millisecond)
	}
	if got, err := os.ReadFile(filepath.Join(b.download, "later.txt")); err != nil || string(got) != "waited for a channel" {
		t.Fatalf("queued file: %q %v", got, err)
	}
}

func TestPhoneOutboxWaitsForTheLAN(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	a := newTestDaemonWith(t, ctx, "phone", func(o *Options) { o.QueueUnreachable = true })
	b := newTestDaemon(t, ctx, "pc")
	pair(t, a, b)
	realAddr, _ := a.store.Lookup("pc")
	a.store.UpdateAddr(b.store.Fingerprint(), "127.0.0.1:1") // the PC is away
	go a.d.runQueue(ctx)

	src := filepath.Join(t.TempDir(), "outbox.txt")
	os.WriteFile(src, []byte("sent when the pc came back"), 0o644)
	reason, err := a.d.SendFilesOrQueue(ctx, "pc", []string{src}, func(string) {})
	if err != nil || !strings.Contains(reason, "back on this network") {
		t.Fatalf("not queued: %q %v", reason, err)
	}
	// The PC shows up on the LAN again (mDNS / NsdManager).
	a.d.AddNearby("pc", realAddr.Addr, b.store.Fingerprint())
	deadline := time.Now().Add(20 * time.Second)
	for len(a.d.Queue()) > 0 {
		if time.Now().After(deadline) {
			t.Fatalf("outbox never drained: %+v", a.d.Queue())
		}
		time.Sleep(100 * time.Millisecond)
	}
	if got, _ := os.ReadFile(filepath.Join(b.download, "outbox.txt")); string(got) != "sent when the pc came back" {
		t.Fatalf("got %q", got)
	}
}
