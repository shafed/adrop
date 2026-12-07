package daemon

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"io"
	"log"
	"net"
	"os"
	"path/filepath"
	"testing"

	"github.com/shafed/adrop/internal/proto"
)

// A file that appears at the destination while a transfer is still streaming
// (a browser saving the same name into Downloads) is never replaced: the
// received file takes the next free name instead.
func TestReceiveNeverOverwritesLateFile(t *testing.T) {
	dir := t.TempDir()
	d := &Daemon{downloadDir: dir, logger: log.New(io.Discard, "", 0)}
	payload := []byte("received bytes")
	sum := sha256.Sum256(payload)
	meta := proto.FileMeta{Name: "report.pdf", Size: int64(len(payload)), SHA256: hex.EncodeToString(sum[:])}
	slot, err := d.reserveSlot(meta)
	if err != nil {
		t.Fatal(err)
	}
	defer slot.release()

	server, client := net.Pipe()
	defer server.Close()
	go func() {
		defer client.Close()
		_ = proto.WriteMessage(client, proto.Header{Type: proto.TypeChunk, Length: int64(len(payload))}, bytes.NewReader(payload))
		// The other program saves its file before this transfer ends.
		_ = os.WriteFile(slot.dest, []byte("browser's file"), 0o644)
		_ = proto.WriteControl(client, proto.Header{Type: proto.TypeFileEnd})
	}()

	got, err := d.receiveOneFile(server, meta, slot, 0)
	if err != nil {
		t.Fatalf("receive: %v", err)
	}
	if b, _ := os.ReadFile(filepath.Join(dir, "report.pdf")); string(b) != "browser's file" {
		t.Fatalf("existing report.pdf now holds %q", b)
	}
	if got == slot.dest {
		t.Fatalf("received file saved over %s", got)
	}
	if b, _ := os.ReadFile(got); string(b) != string(payload) {
		t.Fatalf("%s holds %q, want the received bytes", got, b)
	}
	if _, err := os.Stat(slot.tmp); !os.IsNotExist(err) {
		t.Fatalf("partial left behind: %v", err)
	}
}
