package rns

import (
	"bytes"
	"flag"
	"fmt"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"
)

// Test nodes start from identities in testdata/nodes whose announce stamps
// are already found: under -race the search takes 10-30 s per node, and a
// test cannot talk through a 1.6 hub before it ends. Open reuses a kept stamp
// that still proves work on the node's destination, as it does in production.
// The keys are throwaway, made for these tests only.
//
// Regenerate after a change to what a stamp covers (app name, aspect):
//
//	go test ./internal/rns -run TestNodeFixturesAreStamped -update-fixtures
var updateFixtures = flag.Bool("update-fixtures", false, "find new identities and stamps for testdata/nodes")

// fixtureNodes is more than the package's tests open in all, so no two nodes
// of one run share an identity.
const fixtureNodes = 16

var nextFixture atomic.Int32

func fixtureDir(i int) string { return filepath.Join("testdata", "nodes", fmt.Sprint(i)) }

// nodeDir is a fresh node directory holding the next fixture identity and its
// stamp.
func nodeDir(t *testing.T) string {
	t.Helper()
	src := fixtureDir(int(nextFixture.Add(1)-1) % fixtureNodes)
	dir := t.TempDir()
	for _, name := range []string{identityFile, stampFile} {
		b, err := os.ReadFile(filepath.Join(src, name))
		if err != nil {
			t.Fatalf("node fixture: %v", err)
		}
		if err := os.WriteFile(filepath.Join(dir, name), b, 0o600); err != nil {
			t.Fatal(err)
		}
	}
	return dir
}

// TestNodeFixturesAreStamped checks that every fixture's stamp is taken as it
// is: a stale one would be searched for anew, silently, in every test.
func TestNodeFixturesAreStamped(t *testing.T) {
	for i := 0; i < fixtureNodes; i++ {
		if *updateFixtures {
			makeFixture(t, i)
		}
		want, err := os.ReadFile(filepath.Join(fixtureDir(i), stampFile))
		if err != nil {
			t.Fatal(err)
		}
		dir := t.TempDir()
		for _, name := range []string{identityFile, stampFile} {
			b, err := os.ReadFile(filepath.Join(fixtureDir(i), name))
			if err != nil {
				t.Fatal(err)
			}
			os.WriteFile(filepath.Join(dir, name), b, 0o600)
		}
		n, err := Open(dir, nil)
		if err != nil {
			t.Fatal(err)
		}
		select {
		case <-n.Stamped():
		case <-time.After(5 * time.Second):
			t.Errorf("fixture %d: the kept stamp was not taken; regenerate with -update-fixtures", i)
		}
		n.Close()
		if got, _ := os.ReadFile(filepath.Join(dir, stampFile)); !bytes.Equal(got, want) {
			t.Errorf("fixture %d: the kept stamp was replaced; regenerate with -update-fixtures", i)
		}
	}
}

// makeFixture opens a node in a new directory, waits for its stamp and keeps
// its identity and stamp as fixture i.
func makeFixture(t *testing.T, i int) {
	dir := t.TempDir()
	n, err := Open(dir, nil)
	if err != nil {
		t.Fatal(err)
	}
	select {
	case <-n.Stamped():
	case <-time.After(5 * time.Minute):
		t.Fatal("no stamp")
	}
	n.Close()
	if err := os.MkdirAll(fixtureDir(i), 0o755); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{identityFile, stampFile} {
		b, err := os.ReadFile(filepath.Join(dir, name))
		if err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(filepath.Join(fixtureDir(i), name), b, 0o644); err != nil {
			t.Fatal(err)
		}
	}
}
