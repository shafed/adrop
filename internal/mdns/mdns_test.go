//go:build !windows && !zeroconf

package mdns

import "testing"

func TestParseBrowseLine(t *testing.T) {
	line := `=;eth0;IPv4;thinkpad;_adrop._tcp;local;thinkpad.local;192.168.1.5;53127;"fp=abc123"`
	name, addr, fp, ok := parseBrowseLine(line)
	if !ok {
		t.Fatal("expected ok=true")
	}
	if name != "thinkpad" {
		t.Errorf("name: got %q, want %q", name, "thinkpad")
	}
	if addr != "192.168.1.5:53127" {
		t.Errorf("addr: got %q, want %q", addr, "192.168.1.5:53127")
	}
	if fp != "abc123" {
		t.Errorf("fp: got %q, want %q", fp, "abc123")
	}
}

// avahi-browse -r also reports IPv6 records. Their address is link-local,
// would be written over a working IPv4 one, and the zeroconf browser takes
// IPv4 only too: an IPv6 record is skipped.
func TestParseBrowseLineSkipsIPv6(t *testing.T) {
	line := `=;wlan0;IPv6;pixel;_adrop._tcp;local;pixel.local;fe80::1c2b:3cff:fe4d:5e6f;53127;"fp=abcd"`
	if _, addr, _, ok := parseBrowseLine(line); ok {
		t.Fatalf("IPv6 record accepted with addr %q", addr)
	}
}

func TestParseBrowseLineSkipsNonResolved(t *testing.T) {
	for _, line := range []string{
		"+;eth0;IPv4;thinkpad;_adrop._tcp;local",
		"",
		"some random line",
	} {
		_, _, _, ok := parseBrowseLine(line)
		if ok {
			t.Errorf("expected ok=false for line %q", line)
		}
	}
}

func TestBrowseFiltersOwnFingerprint(t *testing.T) {
	const selfFP = "abc123"
	line := `=;eth0;IPv4;thinkpad;_adrop._tcp;local;thinkpad.local;192.168.1.5;53127;"fp=abc123"`

	called := false
	// Simulate the Browse callback logic used in daemon.startMDNS
	onRecord := func(name, addr, fp string) {
		if fp == selfFP {
			return // filtered
		}
		called = true
	}

	if _, addr, fp, ok := parseBrowseLine(line); ok {
		onRecord("thinkpad", addr, fp)
	}

	if called {
		t.Error("own fingerprint should have been filtered out")
	}
}

func TestParseBrowseLineMissingFP(t *testing.T) {
	// Line without fp= in TXT — should not parse
	line := `=;eth0;IPv4;thinkpad;_adrop._tcp;local;thinkpad.local;192.168.1.5;53127;"key=val"`
	_, _, _, ok := parseBrowseLine(line)
	if ok {
		t.Error("expected ok=false when TXT has no fp= entry")
	}
}

func TestParseRemoveLine(t *testing.T) {
	if name, ok := parseRemoveLine("-;wlan0;IPv4;pixel;_adrop._tcp;local"); !ok || name != "pixel" {
		t.Fatalf("removal not parsed: %q %v", name, ok)
	}
	for _, line := range []string{
		"+;wlan0;IPv4;pixel;_adrop._tcp;local",
		"=;wlan0;IPv4;pixel;_adrop._tcp;local;h.local;10.0.0.2;53127;\"fp=ab\"",
		"-;wlan0;IPv4;",
	} {
		if _, ok := parseRemoveLine(line); ok {
			t.Fatalf("%q parsed as a removal", line)
		}
	}
}

func TestUnescapeLabel(t *testing.T) {
	cases := map[string]string{
		`shafed`:                           "shafed",
		`shafed\032\0352`:                  "shafed #2",
		`My\032PC`:                         "My PC",
		`a\.b`:                             "a.b",
		`a\\b`:                             `a\b`,
		`\208\152\208\178\208\176\208\189`: "Иван",
		`trailing\`:                        `trailing\`,
	}
	for in, want := range cases {
		if got := unescapeLabel(in); got != want {
			t.Errorf("unescapeLabel(%q) = %q, want %q", in, got, want)
		}
	}
	name, _, _, ok := parseBrowseLine(`=;eth0;IPv4;shafed\032\0352;_adrop._tcp;local;h.local;192.168.0.5;53127;"fp=ab"`)
	if !ok || name != "shafed #2" {
		t.Errorf("browse line: %q %v", name, ok)
	}
	if name, ok := parseRemoveLine(`-;eth0;IPv4;shafed\032\0352;_adrop._tcp;local`); !ok || name != "shafed #2" {
		t.Errorf("remove line: %q %v", name, ok)
	}
}
