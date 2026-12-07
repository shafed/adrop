package transport

import (
	"net"
	"testing"
	"time"

	"github.com/shafed/adrop/internal/config"
)

type trustAll struct{}

func (trustAll) IsTrusted(string) (string, bool) { return "x", true }

// A peer that accepts the TCP connection but never answers the TLS handshake
// does not hang Dial: without a timeout it gives up after dialLimit.
func TestDialGivesUpOnSilentPeer(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer ln.Close()
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			defer c.Close() // hold it open, say nothing
		}
	}()
	store, err := config.Open(t.TempDir())
	if err != nil {
		t.Fatal(err)
	}
	old := dialLimit
	dialLimit = 300 * time.Millisecond
	defer func() { dialLimit = old }()

	done := make(chan error, 1)
	go func() {
		_, _, err := Dial(ln.Addr().String(), store.Certificate(), trustAll{})
		done <- err
	}()
	select {
	case err := <-done:
		if err == nil {
			t.Fatal("Dial to a silent peer succeeded")
		}
	case <-time.After(5 * time.Second):
		t.Fatal("Dial to a silent peer still waiting after 5s")
	}
}
