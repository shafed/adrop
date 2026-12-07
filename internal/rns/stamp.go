package rns

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"math/bits"
	"os"
	"path/filepath"
	"runtime"
	"sync"
)

// Announce stamps. Reticulum 1.6 hubs drop an announce that carries no
// proof of work (STAMPS_ENFORCED, DESTINATION_COST 23.5 bits by default), and
// Reticulum-Go v0.9.5 sends none: through such a hub the two devices never
// learn a path to each other (2026-12-07: rnsd 1.0.0 passes the ping test,
// 1.6.2 answers "no path"; on the phone only one public hub still forwarded
// its announce). The stamp proves work on the destination itself, so it is
// computed once and kept.
//
// The format is RNS 1.6 (RNS/Destination.py announce, RNS/Stamps.py) with no
// workblock expansion: the announce's app data ends with
//
//	0xC1 | ext flags (0) | stamp (14) | link cost: fraction, integer
//
// and the stamp is valid for cost c when SHA-256(material | stamp) as a
// big-endian number is at most target(c); material is the destination hash,
// the public key and the name hash. stampBits leading zero bits put the
// product below 2^(256-stampBits) = target(stampBits), which meets every
// cost up to that: 25, as RNS itself stamps (DESTINATION_VALUE).
const (
	stampBits = 25
	// prStampBits proves work on a path request: RNS 1.6 hubs drop one
	// without (PR_COST 15.8).
	prStampBits   = 16
	stampLen      = 14
	stampMarker   = 0xC1
	stampFile     = "announce.stamp"
	extPayloadLen = 2 + stampLen + 2
)

// stampValue is the number of leading zero bits of SHA-256(material|stamp).
func stampValue(material, stamp []byte) int {
	sum := sha256.Sum256(append(append([]byte{}, material...), stamp...))
	n := 0
	for _, b := range sum {
		if b != 0 {
			return n + bits.LeadingZeros8(b)
		}
		n += 8
	}
	return n
}

// leadingZeros reports whether sum starts with at least n zero bits.
func leadingZeros(sum []byte, n int) bool {
	for _, b := range sum {
		if n <= 0 {
			return true
		}
		if n < 8 {
			return b>>(8-n) == 0
		}
		if b != 0 {
			return false
		}
		n -= 8
	}
	return n <= 0
}

// findStamp searches on every core for a stamp worth n bits on material.
func findStamp(ctx context.Context, material []byte, n int) ([]byte, error) {
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	found := make(chan []byte, 1)
	var wg sync.WaitGroup
	for w := 0; w < runtime.NumCPU(); w++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			buf := make([]byte, len(material)+stampLen)
			copy(buf, material)
			stamp := buf[len(material):]
			if _, err := rand.Read(stamp); err != nil {
				return
			}
			for i := 0; ; i++ {
				if i&0xffff == 0 && ctx.Err() != nil {
					return
				}
				sum := sha256.Sum256(buf)
				if leadingZeros(sum[:], n) {
					select {
					case found <- bytes.Clone(stamp):
					default:
					}
					cancel()
					return
				}
				// Count through the stamp as a little-endian number.
				for j := range stamp {
					stamp[j]++
					if stamp[j] != 0 {
						break
					}
				}
			}
		}()
	}
	wg.Wait()
	select {
	case s := <-found:
		return s, nil
	default:
		return nil, ctx.Err()
	}
}

// loadOrMakeStamp returns the stamp kept in dir when it still proves work on
// material, or finds and keeps a new one.
func loadOrMakeStamp(ctx context.Context, dir string, material []byte) ([]byte, error) {
	path := filepath.Join(dir, stampFile)
	if s, err := os.ReadFile(path); err == nil && len(s) == stampLen && stampValue(material, s) >= stampBits {
		return s, nil
	}
	s, err := findStamp(ctx, material, stampBits)
	if err != nil {
		return nil, err
	}
	if err := os.WriteFile(path, s, 0o600); err != nil {
		return nil, err
	}
	return s, nil
}

// stampPayload is the tail of an announce's app data carrying stamp. The
// announced link cost is 0: these destinations take no links.
func stampPayload(stamp []byte) []byte {
	p := make([]byte, 0, extPayloadLen)
	p = append(p, stampMarker, 0x00)
	p = append(p, stamp...)
	return append(p, 0x00, 0x00)
}
