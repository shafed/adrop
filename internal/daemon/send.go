package daemon

import (
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"io/fs"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"time"

	"github.com/shafed/adrop/internal/config"
	"github.com/shafed/adrop/internal/proto"
	"github.com/shafed/adrop/internal/transport"
)

// progressFn receives human-readable progress lines during a send.
type progressFn func(string)

// stagesKey carries a send's progressFn down to the steps that choose its
// route, so the user sees which one it waits on.
type stagesKey struct{}

func withStages(ctx context.Context, progress progressFn) context.Context {
	if progress == nil {
		return ctx
	}
	return context.WithValue(ctx, stagesKey{}, progress)
}

// stage reports the route a send is trying now.
func stage(ctx context.Context, line string) {
	if p, ok := ctx.Value(stagesKey{}).(progressFn); ok {
		p(line)
	}
}

// fileProgressFn receives per-file byte-level progress: (fileIndex, bytesDone, totalBytes).
type fileProgressFn func(fileIndex int, bytesDone, totalBytes int64)

// dialPeer resolves a target (name or fingerprint prefix), dials it, performs
// the Hello exchange, and returns the open connection.
//
// If the initial dial fails and the target has a known FCM token and a relay
// address is configured, dialPeer sends a wake request to the relay (asking
// the phone to open its receive window) and retries once after a short wait.
// Wake retry tuning: after sending an FCM wake, poll the peer this often for up
// to this long, connecting as soon as the phone opens its receive window.
const (
	wakePollInterval = 500 * time.Millisecond
	wakeTimeout      = 15 * time.Second

	// mDNS address-recovery tuning. After a dial fails we first run a blocking
	// one-shot mDNS resolve (refreshAddrViaMDNS, up to its own 3s timeout), which
	// usually corrects the stored address before this loop even runs. The loop
	// then retries the dial while the stored address keeps changing, which also
	// catches a concurrent inbound connect self-healing the address. The timeout
	// is measured from after the resolve, so total recovery latency is the mDNS
	// resolve plus up to mdnsRecoverTimeout.
	mdnsRecoverPoll    = 200 * time.Millisecond
	mdnsRecoverTimeout = 2 * time.Second
)

// directHeadStart is how long the LAN alone is tried before a direct channel
// starts alongside it. In the LAN the TLS handshake takes 0.1–0.2 s; outside
// it the LAN attempt waited out its timeout and the mDNS recovery first,
// 7 s on the phone over mobile data (2026-12-07), before ICE even began.
var directHeadStart = time.Second

func (d *Daemon) dialPeer(ctx context.Context, target string, folders ...bool) (net.Conn, config.Device, error) {
	dev, ok := d.store.Lookup(target)
	if !ok {
		return nil, config.Device{}, fmt.Errorf("no trusted device matching %q", target)
	}
	// With a direct channel to fall back on, a LAN address that does not
	// answer is given up on quickly: the peer is likely in another network.
	node, _ := d.rnsState()
	canGoDirect := node != nil && dev.RNS != ""
	lanTimeout := time.Duration(0)
	if canGoDirect {
		lanTimeout = 5 * time.Second
	}
	var (
		conn      net.Conn
		fp        string
		err       error
		seenOnLAN bool
		wake      string
	)
	if !canGoDirect {
		var lc *tls.Conn
		lc, dev, fp, seenOnLAN, err = d.dialLAN(ctx, target, dev, lanTimeout, nil)
		if err == nil {
			conn = lc
		}
	} else {
		conn, dev, fp, seenOnLAN, err = d.raceLANDirect(ctx, target, dev, lanTimeout)
	}
	// A cancelled send stays cancelled: it is neither woken for nor queued.
	if err != nil && ctx.Err() != nil {
		return nil, dev, ctx.Err()
	}
	// seenOnLAN and wake carry what the recovery attempts learned, so the error
	// returned to the user can name the actual problem instead of repeating the
	// same "connect: …" for three unrelated causes.
	if err != nil {
		// Attempt FCM wake if we have the token and a relay is configured.
		switch {
		case dev.FcmToken == "":
			wake = fmt.Sprintf("No wake was tried: %s hasn't shared an FCM token yet "+
				"(it does so on its next direct connection).", dev.Name)
		case d.relayAddr == "":
			wake = "No wake was tried: no relay is configured (ADROP_RELAY)."
		}
		if dev.FcmToken != "" && d.relayAddr != "" {
			d.logger.Printf("dial %s failed (%v); sending FCM wake via relay", dev.Name, err)
			stage(ctx, "waking "+dev.Name)
			if wakeErr := d.wakeViRelay(ctx, dev); wakeErr != nil {
				d.logger.Printf("FCM wake failed: %v", wakeErr)
				wake = fmt.Sprintf("The wake relay at %s could not be reached: %v.", d.relayAddr, wakeErr)
			} else {
				// Poll for the phone to open its receive window instead of
				// blindly sleeping: retry the dial every wakePollInterval until
				// it succeeds or wakeTimeout elapses. This connects within a
				// second or two of the push arriving rather than always waiting
				// the full timeout.
				//
				// Re-Lookup the device each iteration so we pick up a fresh
				// address: when the phone wakes it re-announces over mDNS, which
				// updates the stored addr. Without this we'd keep dialing the
				// stale IP from before the phone moved networks / changed IP.
				d.logger.Printf("FCM wake sent; waiting up to %s for phone to open receive window…", wakeTimeout)
				deadline := time.Now().Add(wakeTimeout)
				for {
					select {
					case <-ctx.Done():
						return nil, dev, ctx.Err()
					case <-time.After(wakePollInterval):
					}
					if cur, ok := d.store.Lookup(target); ok {
						dev = cur
					}
					var tconn *tls.Conn
					tconn, fp, err = transport.DialContext(ctx, dev.Addr, d.store.Certificate(), d, 0)
					if err == nil {
						conn = tconn
						d.logger.Printf("phone %s woke up; connected at %s", dev.Name, dev.Addr)
						break
					}
					if time.Now().After(deadline) {
						wake = fmt.Sprintf("A wake push was delivered, but %s did not open "+
							"its receive window within %s.", dev.Name, wakeTimeout)
						break
					}
				}
			}
		}
		if err != nil {
			d.logger.Printf("dial %s at %s failed: %v", dev.Name, dev.Addr, err)
			return nil, dev, &unreachableError{dev: dev, err: dialFailure(dev, err, seenOnLAN, wake)}
		}
	}
	if fp != dev.Fingerprint {
		conn.Close()
		return nil, dev, fmt.Errorf("peer fingerprint mismatch for %s", dev.Name)
	}
	// Bound the Hello exchange as well as the dial when a send is cancelled.
	stop := stopConnOnCancel(ctx, conn)
	defer stop()
	// Hello exchange.
	if err := proto.WriteControl(conn, proto.Header{
		Type:        proto.TypeHello,
		Version:     proto.ProtocolVersion,
		RNS:         d.rnsKey(),
		Fingerprint: d.store.Fingerprint(),
		Name:        d.name,
		Addr:        d.advertiseAddr(),
	}); err != nil {
		conn.Close()
		return nil, dev, err
	}
	theirHello, err := proto.ReadHeader(conn)
	if err != nil {
		conn.Close()
		return nil, dev, err
	}
	if len(folders) > 0 && folders[0] && !theirHello.Folders {
		conn.Close()
		return nil, dev, fmt.Errorf("peer does not support folder transfers; update the receiving app")
	}
	d.store.UpdateFcmToken(fp, theirHello.FcmToken)
	d.store.UpdateRNS(fp, theirHello.RNS)
	return conn, dev, nil
}

// dialLAN dials the stored LAN address and, when that fails, refreshes it
// over mDNS and retries while it keeps changing. failed, when set, is closed
// as soon as the first dial fails.
func (d *Daemon) dialLAN(ctx context.Context, target string, dev config.Device, timeout time.Duration, failed chan<- struct{}) (*tls.Conn, config.Device, string, bool, error) {
	conn, fp, err := transport.DialContext(ctx, dev.Addr, d.store.Certificate(), d, timeout)
	if err == nil {
		return conn, dev, fp, false, nil
	}
	if failed != nil {
		close(failed)
	}
	// The peer may have changed IP on the same LAN. Actively refresh its
	// address via a one-shot mDNS resolve, then retry the dial whenever the
	// stored address changes. Bounded by mdnsRecoverTimeout (measured from
	// after the resolve) so a truly unreachable peer still proceeds to the
	// next path.
	seen := d.refreshAddrViaMDNS(ctx, dev.Fingerprint)
	deadline := time.Now().Add(mdnsRecoverTimeout)
	for {
		if cur, ok := d.store.Lookup(target); ok && cur.Addr != dev.Addr {
			dev = cur
			d.logger.Printf("retrying %s at addr %s", dev.Name, dev.Addr)
			conn, fp, err = transport.DialContext(ctx, dev.Addr, d.store.Certificate(), d, timeout)
			if err == nil {
				return conn, dev, fp, seen, nil
			}
		}
		if time.Now().After(deadline) {
			return nil, dev, "", seen, err
		}
		select {
		case <-ctx.Done():
			return nil, dev, "", seen, ctx.Err()
		case <-time.After(mdnsRecoverPoll):
		}
	}
}

// raceLANDirect tries the LAN and, once it has failed or kept silent for
// directHeadStart, a direct channel alongside it. The first connection wins;
// the other is cancelled, or closed when it arrives late. Both failing
// returns the LAN error, which names the address.
func (d *Daemon) raceLANDirect(ctx context.Context, target string, dev config.Device, lanTimeout time.Duration) (net.Conn, config.Device, string, bool, error) {
	type result struct {
		conn   net.Conn
		dev    config.Device
		fp     string
		seen   bool
		err    error
		direct bool
	}
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	results := make(chan result, 2)
	lanFailed := make(chan struct{})
	go func() {
		c, dv, fp, seen, err := d.dialLAN(ctx, target, dev, lanTimeout, lanFailed)
		r := result{dev: dv, fp: fp, seen: seen, err: err}
		if err == nil {
			r.conn = c
		}
		results <- r
	}()
	startDirect := func() {
		stage(ctx, "trying a direct channel")
		go func() {
			c, fp, err := d.dialDirect(ctx, dev)
			results <- result{conn: c, dev: dev, fp: fp, err: err, direct: true}
		}()
	}
	pending := 1
	timer := time.NewTimer(directHeadStart)
	defer timer.Stop()
	directStarted := false
	var lan *result
	for pending > 0 || !directStarted {
		if !directStarted && lan != nil {
			// The LAN gave up before the head start ran out.
			directStarted = true
			pending++
			startDirect()
		}
		select {
		case <-timer.C:
			if !directStarted {
				directStarted = true
				pending++
				startDirect()
			}
		case <-lanFailed:
			lanFailed = nil
			if !directStarted {
				directStarted = true
				pending++
				startDirect()
			}
		case r := <-results:
			pending--
			if r.err == nil {
				if r.direct {
					d.logger.Printf("reached %s over a direct channel", dev.Name)
				}
				cancel()
				// The loser, if it still connects, is closed.
				go func(left int) {
					for ; left > 0; left-- {
						if l := <-results; l.conn != nil {
							l.conn.Close()
						}
					}
				}(pending)
				return r.conn, r.dev, r.fp, r.seen || (lan != nil && lan.seen), nil
			}
			if r.direct {
				d.logger.Printf("direct channel to %s: %v", dev.Name, r.err)
			} else {
				rr := r
				lan = &rr
			}
		}
	}
	return nil, lan.dev, "", lan.seen, lan.err
}

// wakeViRelay POSTs a wake request to the configured relay server, which
// forwards an FCM push to the target device's registration token.
func (d *Daemon) wakeViRelay(ctx context.Context, dev config.Device) error {
	type wakeRequest struct {
		Fingerprint string `json:"fingerprint"`
		Sender      string `json:"sender"`
		FCMToken    string `json:"fcm_token"`
	}
	body, _ := json.Marshal(wakeRequest{
		Fingerprint: dev.Fingerprint,
		Sender:      d.name,
		FCMToken:    dev.FcmToken,
	})
	ctx, cancel := context.WithTimeout(ctx, 10*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, d.relayAddr+"/wake", bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		b, _ := io.ReadAll(resp.Body)
		return fmt.Errorf("relay: status %d: %s", resp.StatusCode, string(b))
	}
	return nil
}

// Interrupt network reads and writes that would otherwise outlive the sender.
func stopConnOnCancel(ctx context.Context, conn net.Conn) func() bool {
	return context.AfterFunc(ctx, func() { _ = conn.SetDeadline(time.Now()) })
}

// SendFiles transfers files to target as a single session. Each file's
// SHA-256 is computed and sent in the manifest for receiver verification.
func (d *Daemon) SendFiles(ctx context.Context, target string, paths []string, progress progressFn) error {
	manifest, fsPaths, err := buildManifestContext(ctx, paths)
	if err != nil {
		return err
	}
	needsFolders := false
	for _, m := range manifest {
		needsFolders = needsFolders || m.RelPath != "" || m.IsDir
	}
	conn, dev, err := d.dialPeer(ctx, target, needsFolders)
	if err != nil {
		return err
	}
	defer conn.Close()
	defer stopConnOnCancel(ctx, conn)()

	if err := proto.WriteControl(conn, proto.Header{
		Type:   proto.TypeSessionStart,
		Kind:   proto.KindFiles,
		Files:  manifest,
		Resume: true,
	}); err != nil {
		return err
	}

	// fileProgress emits a human-readable progress line and sends a TypeProgress
	// frame to the peer so the remote side can show per-file progress too.
	// With several files a line also counts the file among them and the
	// whole send by bytes: "b.txt: 45% · 2/3 · 30%".
	var files, sendBytes int64
	before := make([]int64, len(manifest)) // bytes of the files before each
	nth := make([]int64, len(manifest))    // each file's number among the files
	for i, m := range manifest {
		before[i] = sendBytes
		if !m.IsDir {
			files++
			sendBytes += m.Size
		}
		nth[i] = files
	}
	fileProgress := func(fileIndex int, bytesDone, totalBytes int64) {
		if progress != nil {
			pct := int64(0)
			if totalBytes > 0 {
				pct = bytesDone * 100 / totalBytes
			}
			line := fmt.Sprintf("%s: %d%%", manifest[fileIndex].Name, pct)
			if files > 1 {
				all := int64(100)
				if sendBytes > 0 {
					all = (before[fileIndex] + bytesDone) * 100 / sendBytes
				}
				line += fmt.Sprintf(" · %d/%d · %d%%", nth[fileIndex], files, all)
			}
			progress(line)
		}
		// Best-effort: ignore send errors for advisory progress frames.
		_ = proto.WriteControl(conn, proto.Header{
			Type:       proto.TypeProgress,
			FileIndex:  fileIndex,
			BytesDone:  bytesDone,
			TotalBytes: totalBytes,
		})
	}

	for i, m := range manifest {
		if err := ctx.Err(); err != nil {
			return err // client disconnected (Ctrl-C) — abort before the next file
		}
		if progress != nil {
			progress(fmt.Sprintf("sending %s (%d/%d)…", m.Name, i+1, len(manifest)))
		}
		// Resume query: ask receiver how many bytes of this file it already has.
		if err := proto.WriteControl(conn, proto.Header{
			Type:      proto.TypeResumeQuery,
			FileIndex: i,
			SHA256:    m.SHA256,
		}); err != nil {
			return fmt.Errorf("send resume query for %s: %w", m.Name, err)
		}
		offer, err := proto.ReadHeader(conn)
		if err != nil {
			return fmt.Errorf("read resume offer for %s: %w", m.Name, err)
		}
		if offer.Type != proto.TypeResumeOffer {
			return fmt.Errorf("expected resume_offer for %s, got %s", m.Name, offer.Type)
		}
		resumeOffset := offer.BytesDone

		if err := d.sendOneFile(ctx, conn, i, fsPaths[i], m, resumeOffset, fileProgress); err != nil {
			return fmt.Errorf("send %s: %w", m.Name, err)
		}
		ack, err := proto.ReadHeader(conn)
		if err != nil {
			return fmt.Errorf("read ack for %s: %w", m.Name, err)
		}
		if !ack.OK {
			return fmt.Errorf("peer rejected %s: %s", m.Name, ack.Error)
		}
	}

	if err := proto.WriteControl(conn, proto.Header{Type: proto.TypeSessionEnd}); err != nil {
		return err
	}
	ack, err := proto.ReadHeader(conn)
	if err != nil {
		return err
	}
	if ack.Type != proto.TypeAck || !ack.OK {
		return fmt.Errorf("peer rejected session: %s", ack.Error)
	}
	d.store.SetLastPeer(dev.Fingerprint)
	if progress != nil {
		progress(fmt.Sprintf("sent %d file(s) to %s", len(manifest), dev.Name))
	}
	return nil
}

func (d *Daemon) sendOneFile(ctx context.Context, conn net.Conn, index int, path string, m proto.FileMeta, resumeOffset int64, fp fileProgressFn) error {
	if m.IsDir {
		if err := proto.WriteControl(conn, proto.Header{Type: proto.TypeFileHeader, FileIndex: index}); err != nil {
			return err
		}
		return proto.WriteControl(conn, proto.Header{Type: proto.TypeFileEnd, FileIndex: index})
	}
	f, err := os.Open(path)
	if err != nil {
		return err
	}
	defer f.Close()

	if resumeOffset > 0 && resumeOffset < m.Size {
		if _, err := f.Seek(resumeOffset, io.SeekStart); err != nil {
			return fmt.Errorf("seek to resume offset %d: %w", resumeOffset, err)
		}
	} else {
		resumeOffset = 0
	}

	if err := proto.WriteControl(conn, proto.Header{Type: proto.TypeFileHeader, FileIndex: index}); err != nil {
		return err
	}
	buf := make([]byte, proto.ChunkSize)
	bytesSent := resumeOffset
	for {
		if err := ctx.Err(); err != nil {
			return err // client disconnected (Ctrl-C) — stop mid-file
		}
		n, rerr := f.Read(buf)
		if n > 0 {
			if err := proto.WriteMessage(conn, proto.Header{
				Type: proto.TypeChunk, FileIndex: index, Length: int64(n),
			}, bytesReader(buf[:n])); err != nil {
				return err
			}
			bytesSent += int64(n)
			if fp != nil {
				fp(index, bytesSent, m.Size)
			}
		}
		if rerr == io.EOF {
			break
		}
		if rerr != nil {
			return rerr
		}
	}
	return proto.WriteControl(conn, proto.Header{Type: proto.TypeFileEnd, FileIndex: index})
}

// SendClipboard pushes text to target as a clipboard session.
func (d *Daemon) SendClipboard(ctx context.Context, target string, data []byte, mime string) error {
	if mime == "" {
		mime = "text/plain"
	}
	if len(data) > proto.MaxClipboardSize {
		return fmt.Errorf("clipboard is %d bytes, over the %d-byte limit", len(data), proto.MaxClipboardSize)
	}
	conn, dev, err := d.dialPeer(ctx, target)
	if err != nil {
		return err
	}
	defer conn.Close()
	defer stopConnOnCancel(ctx, conn)()

	if err := proto.WriteControl(conn, proto.Header{Type: proto.TypeSessionStart, Kind: proto.KindClipboard}); err != nil {
		return err
	}
	if err := proto.WriteMessage(conn, proto.Header{
		Type: proto.TypeClipboardData, MIME: mime, Length: int64(len(data)),
	}, bytesReader(data)); err != nil {
		return err
	}
	if err := proto.WriteControl(conn, proto.Header{Type: proto.TypeSessionEnd}); err != nil {
		return err
	}
	ack, err := proto.ReadHeader(conn)
	if err != nil {
		return err
	}
	if !ack.OK {
		return fmt.Errorf("peer rejected clipboard: %s", ack.Error)
	}
	d.store.SetLastPeer(dev.Fingerprint)
	return nil
}

// buildManifest stats and hashes each path, producing the session manifest.
// Directories are walked recursively; each file gets a RelPath relative to
// the directory's parent so the receiver can reconstruct the tree.
// Returns (manifest, fsPaths, error) where fsPaths[i] is the actual file path
// on disk for manifest[i].
func buildManifestContext(ctx context.Context, paths []string) ([]proto.FileMeta, []string, error) {
	if len(paths) == 0 {
		return nil, nil, fmt.Errorf("no files to send")
	}
	var metas []proto.FileMeta
	var fsPaths []string
	for _, p := range paths {
		if err := ctx.Err(); err != nil {
			return nil, nil, err
		}
		p, err := filepath.Abs(p)
		if err != nil {
			return nil, nil, err
		}
		info, err := os.Lstat(p)
		if err != nil {
			return nil, nil, err
		}
		if !info.IsDir() {
			if !info.Mode().IsRegular() {
				return nil, nil, fmt.Errorf("not a regular file: %s", p)
			}
			sum, err := hashFile(ctx, p)
			if err != nil {
				return nil, nil, err
			}
			metas = append(metas, proto.FileMeta{
				Name:   filepath.Base(p),
				Size:   info.Size(),
				SHA256: sum,
			})
			fsPaths = append(fsPaths, p)
			continue
		}
		// Directory: walk and collect all regular files with relative paths.
		// parentDir is the directory containing p, so that the walked files
		// get rel paths starting with the directory name itself.
		parentDir := filepath.Dir(p)
		walkErr := filepath.WalkDir(p, func(entry string, d fs.DirEntry, err error) error {
			if cancelErr := ctx.Err(); cancelErr != nil {
				return cancelErr
			}
			if err != nil {
				return err
			}
			rel, err := filepath.Rel(parentDir, entry)
			if err != nil {
				return err
			}
			// Reject any path that escapes via "..".
			if !validRelPath(filepath.ToSlash(rel)) {
				return fmt.Errorf("unsafe relative path %q", rel)
			}
			fi, err := d.Info()
			if err != nil {
				return err
			}
			if d.IsDir() {
				metas = append(metas, proto.FileMeta{Name: d.Name(), RelPath: filepath.ToSlash(rel), IsDir: true})
				fsPaths = append(fsPaths, entry)
				return nil
			}
			if !fi.Mode().IsRegular() {
				return fmt.Errorf("not a regular file: %s", entry)
			}
			sum, err := hashFile(ctx, entry)
			if err != nil {
				return err
			}
			metas = append(metas, proto.FileMeta{
				Name:    filepath.Base(entry),
				Size:    fi.Size(),
				SHA256:  sum,
				RelPath: filepath.ToSlash(rel),
			})
			fsPaths = append(fsPaths, entry)
			return nil
		})
		if walkErr != nil {
			return nil, nil, walkErr
		}
	}
	if len(metas) == 0 {
		return nil, nil, fmt.Errorf("no files to send")
	}
	return metas, fsPaths, nil
}

func hashFile(ctx context.Context, path string) (string, error) {
	f, err := os.Open(path)
	if err != nil {
		return "", err
	}
	defer f.Close()
	h := sha256.New()
	if _, err := io.Copy(h, contextReader{ctx, f}); err != nil {
		return "", err
	}
	return hex.EncodeToString(h.Sum(nil)), nil
}

type contextReader struct {
	ctx context.Context
	r   io.Reader
}

func (r contextReader) Read(p []byte) (int, error) {
	if err := r.ctx.Err(); err != nil {
		return 0, err
	}
	return r.r.Read(p)
}

// bytesReader avoids importing bytes in multiple files.
func bytesReader(b []byte) io.Reader { return &sliceReader{b: b} }

type sliceReader struct {
	b []byte
	i int
}

func (r *sliceReader) Read(p []byte) (int, error) {
	if r.i >= len(r.b) {
		return 0, io.EOF
	}
	n := copy(p, r.b[r.i:])
	r.i += n
	return n, nil
}
