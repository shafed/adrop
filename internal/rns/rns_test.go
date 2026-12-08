package rns

import (
	"bytes"
	"context"
	"fmt"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"testing"
	"time"
)

// startHub runs the reference Reticulum daemon (Python rnsd) as a transport
// hub with a TCP server, as the public hubs adrop connects to are. A hub made
// of Reticulum-Go does not stand in for it: its TCP server is one interface
// for all clients and forwards announces without its transport ID.
//
// rnsd is taken from ADROP_RNSD or PATH (pip install rns); without it the
// test is skipped.
func startHub(t *testing.T) string {
	t.Helper()
	rnsd := os.Getenv("ADROP_RNSD")
	if rnsd == "" {
		var err error
		if rnsd, err = exec.LookPath("rnsd"); err != nil {
			t.Skip("rnsd not found (set ADROP_RNSD or pip install rns)")
		}
	}
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	port := ln.Addr().(*net.TCPAddr).Port
	ln.Close()
	dir := t.TempDir()
	cfg := fmt.Sprintf(`[reticulum]
  enable_transport = Yes
  share_instance = No
[logging]
  loglevel = 2
[interfaces]
  [[hub]]
    type = TCPServerInterface
    enabled = yes
    listen_ip = 127.0.0.1
    listen_port = %d
`, port)
	if err := os.WriteFile(filepath.Join(dir, "config"), []byte(cfg), 0o600); err != nil {
		t.Fatal(err)
	}
	cmd := exec.Command(rnsd, "--config", dir)
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { cmd.Process.Kill(); cmd.Wait() })
	addr := net.JoinHostPort("127.0.0.1", strconv.Itoa(port))
	deadline := time.Now().Add(15 * time.Second)
	for {
		c, err := net.Dial("tcp", addr)
		if err == nil {
			c.Close()
			return addr
		}
		if time.Now().After(deadline) {
			t.Fatalf("rnsd never listened on %s", addr)
		}
		time.Sleep(100 * time.Millisecond)
	}
}

func openNode(t *testing.T, hub string, trusted func([]byte) bool) *Node {
	t.Helper()
	n, err := Open(nodeDir(t), trusted)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { n.Close() })
	if err := n.ConnectHub(hub); err != nil {
		t.Fatal(err)
	}
	deadline := time.Now().Add(5 * time.Second)
	for !n.Hubs()[hub] {
		if time.Now().After(deadline) {
			t.Fatal("hub connection never came up")
		}
		time.Sleep(20 * time.Millisecond)
	}
	return n
}

// waitStamped waits until each node announces with its stamp: a 1.6 hub
// relays nothing else. Nodes start from fixtures with the stamp already found
// (nodeDir), so this is quick; without them the search is random and slow
// under -race (10-30 s and more, 2026-12-07).
func waitStamped(t *testing.T, nodes ...*Node) {
	t.Helper()
	for _, n := range nodes {
		select {
		case <-n.Stamped():
		case <-time.After(3 * time.Minute):
			t.Fatal("no announce stamp")
		}
	}
}

func TestSignedMessageThroughHub(t *testing.T) {
	hub := startHub(t)
	var a, c *Node
	b := openNode(t, hub, func(pub []byte) bool { return bytes.Equal(pub, a.PublicKey()) })
	a = openNode(t, hub, nil)
	c = openNode(t, hub, nil) // a device b never paired with
	waitStamped(t, b)
	if err := b.Announce(); err != nil {
		t.Fatal(err)
	}

	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	if err := c.Send(ctx, b.PublicKey(), []byte("from a stranger")); err != nil {
		t.Fatalf("stranger send: %v", err)
	}
	if err := a.Send(ctx, b.PublicKey(), []byte("hello over the hub")); err != nil {
		t.Fatalf("send: %v", err)
	}
	select {
	case m := <-b.Inbox():
		if string(m.Body) != "hello over the hub" || !bytes.Equal(m.From, a.PublicKey()) {
			t.Fatalf("got %q from %x", m.Body, m.From[:8])
		}
	case <-ctx.Done():
		t.Fatal("message never arrived")
	}
}

func TestAddressOfMatchesNode(t *testing.T) {
	n, err := Open(nodeDir(t), nil)
	if err != nil {
		t.Fatal(err)
	}
	defer n.Close()
	addr, err := AddressOf(n.PublicKey())
	if err != nil {
		t.Fatal(err)
	}
	if fmt.Sprintf("%x", addr) != n.Address() {
		t.Fatalf("AddressOf %x, node listens on %s", addr, n.Address())
	}
}

func TestLargestMessageFitsOnePacket(t *testing.T) {
	hub := startHub(t)
	var a *Node
	b := openNode(t, hub, func(pub []byte) bool { return bytes.Equal(pub, a.PublicKey()) })
	a = openNode(t, hub, nil)
	waitStamped(t, b)
	b.Announce()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	body := bytes.Repeat([]byte{0x7e}, MaxMessage) // HDLC flag bytes, escaped on the wire
	if err := a.Send(ctx, b.PublicKey(), body); err != nil {
		t.Fatal(err)
	}
	if err := a.Send(ctx, b.PublicKey(), append(body, 0)); err == nil {
		t.Fatal("a message over MaxMessage was accepted")
	}
	select {
	case m := <-b.Inbox():
		if !bytes.Equal(m.Body, body) {
			t.Fatalf("got %d bytes", len(m.Body))
		}
	case <-ctx.Done():
		t.Fatalf("a %d-byte message never arrived", MaxMessage)
	}
}

func TestMessageGoesAroundTheHubThePathRunsThrough(t *testing.T) {
	h1, h2 := startHub(t), startHub(t)
	var a *Node
	b := openNode(t, h1, func(pub []byte) bool { return bytes.Equal(pub, a.PublicKey()) })
	a = openNode(t, h1, nil)
	for _, n := range []*Node{a, b} {
		if err := n.ConnectHub(h2); err != nil {
			t.Fatal(err)
		}
	}
	waitStamped(t, a, b)
	bAddr, _ := AddressOf(b.PublicKey())
	// Both hubs must have relayed b's announce to a, so a knows each hub's
	// transport ID.
	deadline := time.Now().Add(30 * time.Second)
	for {
		b.Announce()
		time.Sleep(time.Second)
		a.mu.Lock()
		known := a.hubs[h1].transportID() != nil && a.hubs[h2].transportID() != nil
		a.mu.Unlock()
		if known && a.tr.HasPath(bAddr) {
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("a never learned b's path and both hubs")
		}
	}

	// b leaves the hub a's path goes through; a learns of it no sooner than
	// b's next announce.
	via := a.tr.NextHopInterface(bAddr)
	if via != h1 && via != h2 {
		t.Fatalf("path to b through %q", via)
	}
	b.DropHub(via)
	time.Sleep(time.Second)

	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := a.Send(ctx, b.PublicKey(), []byte("around the dead hub")); err != nil {
		t.Fatalf("send: %v", err)
	}
	select {
	case m := <-b.Inbox():
		if string(m.Body) != "around the dead hub" {
			t.Fatalf("got %q", m.Body)
		}
	case <-ctx.Done():
		t.Fatalf("the message went only through %s, which b left", via)
	}
	// The copy through the path hub, had it arrived, is not delivered twice.
	select {
	case m := <-b.Inbox():
		t.Fatalf("delivered twice: %q", m.Body)
	case <-time.After(2 * time.Second):
	}
}

func TestCopiesThroughSeveralHubsAreDeliveredOnce(t *testing.T) {
	h1, h2 := startHub(t), startHub(t)
	var a *Node
	b := openNode(t, h1, func(pub []byte) bool { return bytes.Equal(pub, a.PublicKey()) })
	a = openNode(t, h1, nil)
	for _, n := range []*Node{a, b} {
		n.ConnectHub(h2)
	}
	waitStamped(t, a, b)
	b.Announce()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	for i := 0; i < 3; i++ {
		if err := a.Send(ctx, b.PublicKey(), []byte(fmt.Sprintf("m%d", i))); err != nil {
			t.Fatal(err)
		}
	}
	got := map[string]int{}
	timeout := time.After(5 * time.Second)
	for {
		select {
		case m := <-b.Inbox():
			got[string(m.Body)]++
			continue
		case <-timeout:
		}
		break
	}
	for i := 0; i < 3; i++ {
		if k := fmt.Sprintf("m%d", i); got[k] != 1 {
			t.Fatalf("%s delivered %d times (%v)", k, got[k], got)
		}
	}
}

func TestFreshNodeFindsAPathByAsking(t *testing.T) {
	hub := startHub(t)
	var b *Node
	a := openNode(t, hub, func(pub []byte) bool { return bytes.Equal(pub, b.PublicKey()) })
	waitStamped(t, a)
	// Announced, stamped, once: the hub knows a path. Open's own announce may
	// have gone before the hub connection was up — with a kept stamp it goes
	// at once — so a announces here, after openNode saw the hub connected.
	if err := a.Announce(); err != nil {
		t.Fatal(err)
	}
	// The hub repeats an announce once, some seconds later; b must not
	// catch that repeat.
	time.Sleep(15 * time.Second)

	// b starts now, as the phone's core does when the app opens: it holds no
	// path and a will not announce again for minutes.
	b = openNode(t, hub, nil)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := b.Send(ctx, a.PublicKey(), []byte("asked the way")); err != nil {
		t.Fatalf("send from a fresh node: %v", err)
	}
	select {
	case m := <-a.Inbox():
		if string(m.Body) != "asked the way" {
			t.Fatalf("got %q", m.Body)
		}
	case <-ctx.Done():
		t.Fatal("never arrived")
	}
}
