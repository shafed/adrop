package daemon

import (
	"context"
	"crypto/tls"
	"io"
	"log"
	"net"
	"testing"
	"time"

	"github.com/shafed/adrop/internal/config"
)

// A LAN host that connects and says nothing (no TLS handshake, or no Hello
// after it) is dropped after peerTimeout instead of holding a goroutine and a
// socket for good.
func TestSilentPeerConnectionsAreDropped(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	store, err := config.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	port := freePort(t)
	d, err := New(Options{
		Store: store, Name: "pc", Port: port, AdvertiseIP: "127.0.0.1", ListenIP: "127.0.0.1",
		DownloadDir: t.TempDir(), Logger: log.New(io.Discard, "", 0),
		ClipboardSet: func(context.Context, []byte, string) error { return nil },
	})
	if err != nil {
		t.Fatal(err)
	}
	d.peerTimeout = 300 * time.Millisecond
	go d.runPeerListener(ctx)
	waitListening(t, "127.0.0.1", port)
	addr := net.JoinHostPort("127.0.0.1", itoa(port))

	// No handshake at all.
	raw, err := net.Dial("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	defer raw.Close()
	if !closedWithin(raw, 3*time.Second) {
		t.Fatal("silent TCP connection still open after the handshake timeout")
	}

	// A trusted peer that completes the handshake and never sends its Hello.
	peer, err := config.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	if err := store.AddDevice(config.Device{Name: "phone", Fingerprint: peer.Fingerprint()}); err != nil {
		t.Fatal(err)
	}
	conn, err := tls.Dial("tcp", addr, &tls.Config{
		Certificates: []tls.Certificate{peer.Certificate()}, InsecureSkipVerify: true,
	})
	if err != nil {
		t.Fatalf("tls dial: %v", err)
	}
	defer conn.Close()
	if !closedWithin(conn, 3*time.Second) {
		t.Fatal("connection without a Hello still open after the timeout")
	}
}

// closedWithin reports whether the other end closes c before d elapses.
func closedWithin(c net.Conn, d time.Duration) bool {
	c.SetReadDeadline(time.Now().Add(d))
	_, err := c.Read(make([]byte, 1))
	if ne, ok := err.(net.Error); ok && ne.Timeout() {
		return false
	}
	return err != nil
}
