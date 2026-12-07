package notify

import (
	"encoding/xml"
	"strings"
	"testing"
)

// The toast's text is peer-controlled (clipboard preview, file and device
// names). PowerShell also ends a '...' string at U+2018..U+201B, so the text
// must never be spliced into the script: it travels in the environment as XML.
func TestToastTextStaysOutOfScript(t *testing.T) {
	summary := "Clipboard from ‘phone’"
	body := "don’t'; Start-Process calc; '‛‚ <b>&\"\x00"
	env := toastEnv(summary, body)
	if strings.Contains(toastScript, "don") || strings.Contains(toastScript, "calc") {
		t.Fatalf("peer text in script: %s", toastScript)
	}
	if !strings.Contains(toastScript, "$env:"+toastEnvVar) {
		t.Fatalf("script does not read %s: %s", toastEnvVar, toastScript)
	}
	val, ok := strings.CutPrefix(env, toastEnvVar+"=")
	if !ok {
		t.Fatalf("env entry %q does not set %s", env, toastEnvVar)
	}
	var doc struct {
		Texts []string `xml:"visual>binding>text"`
	}
	if err := xml.Unmarshal([]byte(val), &doc); err != nil {
		t.Fatalf("toast XML %q: %v", val, err)
	}
	want := []string{summary, strings.ReplaceAll(body, "\x00", "�")}
	if len(doc.Texts) != 2 || doc.Texts[0] != want[0] || doc.Texts[1] != want[1] {
		t.Fatalf("toast texts = %q, want %q", doc.Texts, want)
	}
}
