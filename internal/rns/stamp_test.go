package rns

import (
	"bytes"
	"context"
	"crypto/rand"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestStampIsFoundKeptAndReused(t *testing.T) {
	material := make([]byte, 16+64+10)
	rand.Read(material)
	dir := t.TempDir()

	start := time.Now()
	s, err := loadOrMakeStamp(context.Background(), dir, material)
	if err != nil {
		t.Fatal(err)
	}
	t.Logf("stamp of %d bits found in %v", stampBits, time.Since(start))
	if len(s) != stampLen || stampValue(material, s) < stampBits {
		t.Fatalf("stamp %x is worth %d bits", s, stampValue(material, s))
	}

	again, err := loadOrMakeStamp(context.Background(), dir, material)
	if err != nil || !bytes.Equal(again, s) {
		t.Fatalf("the kept stamp was not reused: %x, %v", again, err)
	}

	// A stamp for other material is found anew, not trusted from the file.
	other := append(bytes.Clone(material[:len(material)-1]), material[len(material)-1]^1)
	if fresh, err := loadOrMakeStamp(context.Background(), dir, other); err != nil || stampValue(other, fresh) < stampBits {
		t.Fatalf("stamp for other material: %x, %v", fresh, err)
	}
	if kept, _ := os.ReadFile(filepath.Join(dir, stampFile)); stampValue(other, kept) < stampBits {
		t.Fatal("the new stamp was not kept")
	}
}

func TestStampSearchStopsOnCancel(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := findStamp(ctx, []byte("material"), stampBits); err == nil {
		t.Fatal("a cancelled search returned a stamp")
	}
}

func TestStampPayloadLayout(t *testing.T) {
	stamp := bytes.Repeat([]byte{0xAB}, stampLen)
	p := stampPayload(stamp)
	// RNS reads the last 18 bytes: marker, flags, stamp, link cost with the
	// integer part (top bit clear) last.
	if len(p) != extPayloadLen || p[0] != stampMarker || p[1] != 0 ||
		!bytes.Equal(p[2:2+stampLen], stamp) || p[len(p)-1]&0x80 != 0 {
		t.Fatalf("payload %x", p)
	}
}

func TestLeadingZeros(t *testing.T) {
	for _, c := range []struct {
		sum  []byte
		n    int
		want bool
	}{
		{[]byte{0x00, 0x00, 0x7f}, 17, true},
		{[]byte{0x00, 0x00, 0x80}, 17, false},
		{[]byte{0x00, 0x00, 0x80}, 16, true},
		{[]byte{0x00, 0x01}, 15, true},
		{[]byte{0x00, 0x01}, 16, false},
		{[]byte{0x10}, 3, true},
		{[]byte{0x10}, 4, false},
	} {
		if got := leadingZeros(c.sum, c.n); got != c.want {
			t.Errorf("leadingZeros(%x, %d) = %v", c.sum, c.n, got)
		}
	}
}
