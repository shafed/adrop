package daemon

import (
	"strings"
	"testing"
	"unicode/utf8"
)

// The clipboard notification preview is cut on a rune boundary, never inside
// a multi-byte character.
func TestClipPreviewKeepsUTF8(t *testing.T) {
	in := strings.Repeat("a", 59) + strings.Repeat("Ж", 10)
	got := clipPreview([]byte(in))
	if !utf8.ValidString(got) {
		t.Fatalf("preview %q is not valid UTF-8", got)
	}
	if want := strings.Repeat("a", 59) + "…"; got != want {
		t.Fatalf("preview = %q, want %q", got, want)
	}
	if got := clipPreview([]byte("  short  ")); got != "short" {
		t.Fatalf("short preview = %q", got)
	}
}
