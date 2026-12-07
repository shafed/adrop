//go:build !windows && !zeroconf

// Package mdns advertises and discovers the _adrop._tcp DNS-SD service using
// the avahi CLI tools (avahi-publish-service and avahi-browse from avahi-utils).
//
// Security note: mDNS records are used only to update the IP/port of already-
// paired devices. The actual connection still uses pinned mTLS, so a spoofed
// mDNS record can cause a connection attempt to the wrong host, which will fail
// the TLS fingerprint check and be rejected.
package mdns

import (
	"bufio"
	"context"
	"fmt"
	"log"
	"net"
	"os/exec"
	"strconv"
	"strings"
	"time"
)

// Advertise runs avahi-publish-service in the background, announcing name on
// _adrop._tcp at port with a TXT record "fp=<fingerprint>".
// It restarts avahi-publish-service if it exits unexpectedly and blocks until
// ctx is cancelled. If avahi-publish-service is not installed it logs a warning
// and returns nil.
func Advertise(ctx context.Context, name string, port int, fingerprint string) error {
	if _, err := exec.LookPath("avahi-publish-service"); err != nil {
		log.Printf("mdns: avahi-publish-service not found, skipping advertisement (%v)", err)
		return nil
	}
	for {
		cmd := exec.CommandContext(ctx,
			"avahi-publish-service",
			name,
			"_adrop._tcp",
			strconv.Itoa(port),
			"fp="+fingerprint,
		)
		if err := cmd.Run(); err != nil {
			if ctx.Err() != nil {
				return nil
			}
			log.Printf("mdns: avahi-publish-service exited: %v; restarting in 5s", err)
			select {
			case <-ctx.Done():
				return nil
			case <-time.After(5 * time.Second):
			}
		}
		if ctx.Err() != nil {
			return nil
		}
	}
}

// Browse runs avahi-browse -rp _adrop._tcp and calls onRecord for each
// resolved peer record with (name, "addr:port", fingerprint-from-TXT), and
// onRemove (if non-nil) with the name of each service that went away.
// It blocks until ctx is cancelled. If avahi-browse is not installed it logs a
// warning and returns nil.
func Browse(ctx context.Context, onRecord func(name, addr, fp string), onRemove func(name string)) error {
	if _, err := exec.LookPath("avahi-browse"); err != nil {
		log.Printf("mdns: avahi-browse not found, skipping discovery (%v)", err)
		return nil
	}
	for {
		// Without -t avahi-browse keeps running and reports changes, so any
		// exit is unexpected; back off rather than respawn in a tight loop.
		err := runBrowse(ctx, "-rp", onRecord, onRemove)
		if ctx.Err() != nil {
			return nil
		}
		log.Printf("mdns: avahi-browse exited (%v); restarting in 5s", err)
		select {
		case <-ctx.Done():
			return nil
		case <-time.After(5 * time.Second):
		}
	}
}

// ResolveOnce runs a single avahi-browse pass (it self-terminates with -t) and
// invokes onRecord for each resolved _adrop._tcp record found in the cache, then
// returns. Use it to actively refresh a peer's address on demand — e.g. when a
// direct dial fails because the peer changed IP — rather than waiting for the
// continuous Browse loop to observe the next announcement. If avahi-browse is
// not installed it returns nil without calling onRecord.
func ResolveOnce(ctx context.Context, onRecord func(name, addr, fp string)) error {
	if _, err := exec.LookPath("avahi-browse"); err != nil {
		return nil
	}
	return runBrowse(ctx, "-rtp", onRecord, nil)
}

func runBrowse(ctx context.Context, flags string, onRecord func(name, addr, fp string), onRemove func(name string)) error {
	cmd := exec.CommandContext(ctx, "avahi-browse", flags, "_adrop._tcp")
	stdout, err := cmd.StdoutPipe()
	if err != nil {
		return fmt.Errorf("stdout pipe: %w", err)
	}
	if err := cmd.Start(); err != nil {
		return fmt.Errorf("start: %w", err)
	}
	scanner := bufio.NewScanner(stdout)
	for scanner.Scan() {
		line := scanner.Text()
		if name, addr, fp, ok := parseBrowseLine(line); ok {
			onRecord(name, addr, fp)
		} else if name, ok := parseRemoveLine(line); ok && onRemove != nil {
			onRemove(name)
		}
	}
	return cmd.Wait()
}

// parseBrowseLine parses a resolved record from avahi-browse -rtp output.
// Resolved lines start with '=' and have this format:
//
//	=;eth0;IPv4;name;_adrop._tcp;local;hostname.local;192.168.1.5;53127;txt="fp=abc123"
//
// Fields: event, iface, proto, name, type, domain, hostname, address, port, txt...
func parseBrowseLine(line string) (name, addr, fp string, ok bool) {
	if !strings.HasPrefix(line, "=") {
		return "", "", "", false
	}
	fields := strings.SplitN(line, ";", 10)
	if len(fields) < 10 {
		return "", "", "", false
	}
	// IPv4 only, like the zeroconf browser: an IPv6 record (usually
	// link-local, without a zone) would overwrite a working IPv4 address.
	if fields[2] != "IPv4" {
		return "", "", "", false
	}
	// fields[3]=name, fields[7]=address, fields[8]=port, fields[9]=txt
	recName := unescapeLabel(fields[3])
	address := fields[7]
	portStr := fields[8]
	txtField := fields[9]

	if recName == "" || address == "" || portStr == "" {
		return "", "", "", false
	}
	port, err := strconv.Atoi(portStr)
	if err != nil {
		return "", "", "", false
	}

	fp = extractFP(txtField)
	if fp == "" {
		return "", "", "", false
	}

	return recName, net.JoinHostPort(address, strconv.Itoa(port)), fp, true
}

// parseRemoveLine parses a removal from avahi-browse -p output:
//
//	-;eth0;IPv4;name;_adrop._tcp;local
func parseRemoveLine(line string) (name string, ok bool) {
	fields := strings.Split(line, ";")
	if len(fields) < 6 || fields[0] != "-" || fields[3] == "" {
		return "", false
	}
	return unescapeLabel(fields[3]), true
}

// extractFP finds "fp=<value>" in a TXT record string.
// The field may look like: txt="fp=abc123" or fp=abc123 or "fp=abc123" "key=val"
func extractFP(txt string) string {
	// Split by whitespace and quotes to find the fp= token
	for _, part := range strings.Fields(txt) {
		part = strings.Trim(part, `"'`)
		if strings.HasPrefix(part, "fp=") {
			return strings.TrimPrefix(part, "fp=")
		}
	}
	return ""
}

// unescapeLabel undoes avahi-browse -p's escaping of a service name: a byte
// outside printable ASCII (and a space) as \DDD in decimal, '.' and '\\' as
// a backslash and the character. "shafed\032\0352" is "shafed #2", the name
// avahi gives the second service called "shafed".
func unescapeLabel(s string) string {
	if !strings.Contains(s, `\`) {
		return s
	}
	var b strings.Builder
	for i := 0; i < len(s); i++ {
		if s[i] != '\\' || i+1 >= len(s) {
			b.WriteByte(s[i])
			continue
		}
		if i+3 < len(s) && isDigit(s[i+1]) && isDigit(s[i+2]) && isDigit(s[i+3]) {
			if v, err := strconv.Atoi(s[i+1 : i+4]); err == nil && v < 256 {
				b.WriteByte(byte(v))
				i += 3
				continue
			}
		}
		b.WriteByte(s[i+1])
		i++
	}
	return b.String()
}

func isDigit(c byte) bool { return c >= '0' && c <= '9' }
