//go:build windows || ipctcp

package ipc

import (
	"bufio"
	"net"
	"path/filepath"
	"testing"
	"time"
)

func TestTokenEndpointAdmitsOnlyTheTokenHolder(t *testing.T) {
	t.Setenv("ADROP_IPC_FILE", filepath.Join(t.TempDir(), "ipc.json"))
	ln, addr, closeLn, err := Listen()
	if err != nil {
		t.Fatal(err)
	}
	defer closeLn()
	got := make(chan string, 2)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			line, _ := bufio.NewReader(c).ReadString('\n')
			got <- line
			c.Close()
		}
	}()

	// Without the token: closed, never handed to the daemon.
	stranger, err := net.Dial("tcp", addr)
	if err != nil {
		t.Fatal(err)
	}
	stranger.Write([]byte("not-the-token\n{\"cmd\":\"status\"}\n"))
	stranger.Close()

	c, err := Dial()
	if err != nil {
		t.Fatal(err)
	}
	c.Write([]byte("{\"cmd\":\"status\"}\n"))
	select {
	case line := <-got:
		if line != "{\"cmd\":\"status\"}\n" {
			t.Fatalf("daemon read %q", line)
		}
	case <-time.After(5 * time.Second):
		t.Fatal("the token holder was not admitted")
	}
	select {
	case line := <-got:
		t.Fatalf("a connection without the token got through: %q", line)
	case <-time.After(300 * time.Millisecond):
	}
}

// Connections that never send the token do not hold up the window: the token
// is checked per connection, not inside Accept one at a time.
func TestSilentConnectionsDoNotStallAccept(t *testing.T) {
	t.Setenv("ADROP_IPC_FILE", filepath.Join(t.TempDir(), "ipc.json"))
	ln, addr, closeLn, err := Listen()
	if err != nil {
		t.Fatal(err)
	}
	defer closeLn()
	accepted := make(chan struct{}, 1)
	go func() {
		for {
			c, err := ln.Accept()
			if err != nil {
				return
			}
			accepted <- struct{}{}
			c.Close()
		}
	}()
	for range 3 {
		s, err := net.Dial("tcp", addr)
		if err != nil {
			t.Fatal(err)
		}
		defer s.Close()
	}
	time.Sleep(100 * time.Millisecond) // the silent ones reach Accept first
	c, err := Dial()
	if err != nil {
		t.Fatal(err)
	}
	defer c.Close()
	select {
	case <-accepted:
	case <-time.After(2 * time.Second):
		t.Fatal("the token holder waited behind silent connections")
	}
}
