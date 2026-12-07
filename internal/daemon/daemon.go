// Package daemon implements the resident adrop process: it listens for
// incoming pinned-TLS sessions from trusted peers (receiving files and
// clipboard pushes), serves the CLI over a Unix socket, and originates
// outgoing transfers and pairing.
package daemon

import (
	"context"
	"fmt"
	"log"
	"net"
	"os"
	"sort"
	"sync"
	"sync/atomic"
	"time"

	"github.com/shafed/adrop/internal/clipboard"
	"github.com/shafed/adrop/internal/config"
	"github.com/shafed/adrop/internal/direct"
	"github.com/shafed/adrop/internal/ipc"
	"github.com/shafed/adrop/internal/mdns"
	"github.com/shafed/adrop/internal/transport"
	"github.com/shafed/adrop/internal/update"
)

// DefaultPort is the TCP port the daemon listens on for peer connections.
const DefaultPort = 53127

// Daemon ties together the store, the TLS peer listener, and the IPC socket.
type Daemon struct {
	store    *config.Store
	name     string
	listenIP string // bind address for the TLS listener ("" = all)
	port     int

	// tcpAddr is the host:port advertised in pairing (LAN IP:port). When
	// autoIP is true it was auto-detected and may be refreshed later (see
	// refreshAdvertiseAddr); guarded by addrMu since refresh can race with
	// concurrent reads from in-flight Hello exchanges.
	addrMu  sync.RWMutex
	tcpAddr string
	autoIP  bool // true when Options.AdvertiseIP was empty (auto-detect)

	// relayAddr is the base URL of an adrop-relay server (e.g.
	// "http://relay.example.com:8080"). When non-empty and a direct dial
	// fails, the daemon POSTs a wake request to the relay so the phone opens
	// its receive window via FCM, then retries the dial.
	relayAddr string

	logger *log.Logger

	// peerTimeout bounds the TLS handshake and the Hello of an inbound peer
	// connection, so a host that connects and stays silent is dropped.
	peerTimeout time.Duration

	// pairWindow, when non-nil, allows the next inbound connection from an
	// as-yet-untrusted peer to complete pairing. Guarded by pairMu.
	pairMu     sync.Mutex
	pairWindow *pairSession

	downloadDir string

	// slots records the .adrop-part paths in-flight receives are streaming
	// into, so two sessions receiving the same file name never share one temp
	// file (see reserveSlot). Guarded by slotMu.
	slotMu sync.Mutex
	slots  map[string]struct{}

	// clipboardSet writes received clipboard data; overridable in tests.
	clipboardSet func(ctx context.Context, data []byte, mime string) error
	// clipboardGet reads local clipboard for outgoing push; overridable.
	clipboardGet func(ctx context.Context, mime string) ([]byte, error)

	// tapPair admits tap-pairing connections (Options.TapPair); tapPairs are
	// the ones waiting for an answer, by PairInfo.ID. Guarded by tapMu.
	tapPair  bool
	tapMu    sync.Mutex
	tapPairs map[string]*pendingPair
	// tapInbound counts inbound tap pairings in progress (maxInboundTapPairs).
	tapInbound atomic.Int32

	// nearby holds the adrop devices mDNS currently announces, by service
	// name. Guarded by nearbyMu.
	nearbyMu sync.Mutex
	nearby   map[string]ipc.NearbyInfo

	rnsFields

	// updater checks and downloads updates (update-check, update-download).
	updater update.Updater

	// subscribers receive broadcast receive-events (GUI feed). Guarded by subMu.
	subMu sync.Mutex
	subs  map[chan ipc.Event]struct{}
}

// Options configures a Daemon.
type Options struct {
	Store       *config.Store
	Name        string // device name; defaults to hostname
	Port        int    // TLS listen port; defaults to DefaultPort
	AdvertiseIP string // LAN IP to advertise in pairing; auto-detected if ""
	ListenIP    string // bind address for the TLS listener ("" = all interfaces)
	DownloadDir string // where received files land; defaults to ~/Downloads
	// RelayAddr is the base URL of an adrop-relay server. When set, a failed
	// direct dial triggers an FCM wake via the relay before retrying once.
	// Reads from env ADROP_RELAY if empty. Example: "http://relay.example.com:8080"
	RelayAddr string
	Logger    *log.Logger

	// TapPair lets the peer listener admit tap-pairing connections (TLS
	// without pinning, ALPN transport.PairALPN) and PairWith start them.
	TapPair bool

	// Reticulum connects the daemon to public Reticulum hubs so paired
	// devices reach it outside the LAN; RNSHubs replaces the built-in hub
	// list and the catalog (tests, a private hub).
	Reticulum bool
	RNSHubs   []string

	// QueueUnreachable queues sends to a device that cannot be reached and
	// retries them, also without Reticulum: the phone's outbox, which sends
	// once the PC is back on the network.
	QueueUnreachable bool

	// ClipboardSet/Get override the system clipboard (used in tests). When nil
	// the wl-clipboard-backed defaults are used.
	ClipboardSet func(ctx context.Context, data []byte, mime string) error
	ClipboardGet func(ctx context.Context, mime string) ([]byte, error)

	// Updater replaces the default update.New for this OS (tests point it
	// at a local release server).
	Updater *update.Updater
}

// New constructs a Daemon from Options.
func New(opt Options) (*Daemon, error) {
	if opt.Store == nil {
		return nil, fmt.Errorf("daemon: nil store")
	}
	name := opt.Name
	if name == "" {
		name, _ = os.Hostname()
		if name == "" {
			name = "adrop-pc"
		}
	}
	port := opt.Port
	if port == 0 {
		port = DefaultPort
	}
	logger := opt.Logger
	if logger == nil {
		logger = log.New(os.Stderr, "adrop: ", log.LstdFlags)
	}
	dl := opt.DownloadDir
	if dl == "" {
		home, _ := os.UserHomeDir()
		dl = home + "/Downloads"
	}
	ip := opt.AdvertiseIP
	if ip == "" {
		ip = detectLANIP()
	}
	relay := opt.RelayAddr
	if relay == "" {
		relay = os.Getenv("ADROP_RELAY")
	}
	d := &Daemon{
		store:        opt.Store,
		name:         name,
		port:         port,
		listenIP:     opt.ListenIP,
		tcpAddr:      net.JoinHostPort(ip, fmt.Sprint(port)),
		autoIP:       opt.AdvertiseIP == "",
		relayAddr:    relay,
		logger:       logger,
		peerTimeout:  30 * time.Second,
		downloadDir:  dl,
		clipboardSet: opt.ClipboardSet,
		clipboardGet: opt.ClipboardGet,
		subs:         make(map[chan ipc.Event]struct{}),
		tapPair:      opt.TapPair,
		tapPairs:     make(map[string]*pendingPair),
		nearby:       make(map[string]ipc.NearbyInfo),
	}
	d.rnsEnabled, d.rnsHubs = opt.Reticulum, opt.RNSHubs
	d.queueAll = opt.QueueUnreachable
	d.pongs = make(map[string]chan struct{})
	d.iceSetups = make(map[string]chan direct.Msg)
	d.queueKick = make(chan struct{}, 1)
	d.clips = make(map[string]*clipParts)
	if opt.Updater != nil {
		d.updater = *opt.Updater
	} else {
		d.updater = update.New(updatePlatform())
	}
	if d.clipboardSet == nil {
		d.clipboardSet = clipboard.Copy
	}
	if d.clipboardGet == nil {
		d.clipboardGet = clipboard.Get
	}
	return d, nil
}

// IsTrusted implements transport.PeerVerifier. During an open pairing window
// the expected (still-untrusted) fingerprint is also accepted.
func (d *Daemon) IsTrusted(fp string) (string, bool) {
	if name, ok := d.store.IsTrusted(fp); ok {
		return name, true
	}
	d.pairMu.Lock()
	ps := d.pairWindow
	d.pairMu.Unlock()
	if ps != nil && (ps.expectFingerprint == "" || ps.expectFingerprint == fp) {
		return ps.expectName, true
	}
	return "", false
}

// runPeerListener opens the pinned-TLS listener and serves inbound peer
// connections until ctx is canceled. It is used by Run and, standalone, by
// tests that run multiple daemons in one process.
func (d *Daemon) runPeerListener(ctx context.Context) error {
	if err := os.MkdirAll(d.downloadDir, 0o755); err != nil {
		return fmt.Errorf("create download dir: %w", err)
	}
	tlsLn, err := transport.Listen(net.JoinHostPort(d.listenIP, fmt.Sprint(d.port)), d.store.Certificate(), d, d.allowTapPair)
	if err != nil {
		return fmt.Errorf("tls listen: %w", err)
	}
	defer tlsLn.Close()
	go func() { <-ctx.Done(); tlsLn.Close() }()
	d.acceptLoop(ctx, tlsLn, d.handlePeer)
	return ctx.Err()
}

// Serve runs the peer listener, Reticulum (when on) and the send queue, with
// no IPC socket and no avahi: the embedded core of the phone app, where
// the platform does discovery (NsdManager) and the UI calls in directly.
func (d *Daemon) Serve(ctx context.Context) error {
	if d.rnsEnabled {
		d.startRNS(ctx)
	} else if d.queueAll {
		go d.runQueue(ctx)
	}
	return d.runPeerListener(ctx)
}

// Subscribe registers for daemon events (receives, pairings, the queue);
// cancel stops them.
func (d *Daemon) Subscribe() (<-chan ipc.Event, func()) { return d.subscribe() }

// Name is the name this device announces.
func (d *Daemon) Name() string { return d.name }

// Run starts the TLS peer listener and the IPC socket and blocks until ctx is
// canceled or a fatal error occurs.
func (d *Daemon) Run(ctx context.Context) error {
	if err := os.MkdirAll(d.downloadDir, 0o755); err != nil {
		return fmt.Errorf("create download dir: %w", err)
	}

	tlsLn, err := transport.Listen(net.JoinHostPort(d.listenIP, fmt.Sprint(d.port)), d.store.Certificate(), d, d.allowTapPair)
	if err != nil {
		return fmt.Errorf("tls listen: %w", err)
	}
	defer tlsLn.Close()

	ipcLn, sockPath, closeIPC, err := ipc.Listen()
	if err != nil {
		return fmt.Errorf("ipc listen: %w", err)
	}
	defer closeIPC()

	d.logger.Printf("listening for peers on %s, IPC at %s", d.tcpAddr, sockPath)

	d.startMDNS(ctx)
	if d.rnsEnabled {
		d.startRNS(ctx)
	}

	var wg sync.WaitGroup
	wg.Add(2)
	go func() { defer wg.Done(); d.acceptLoop(ctx, tlsLn, d.handlePeer) }()
	go func() { defer wg.Done(); d.acceptLoop(ctx, ipcLn, d.handleIPC) }()

	<-ctx.Done()
	tlsLn.Close()
	ipcLn.Close()
	wg.Wait()
	return ctx.Err()
}

// acceptLoop accepts connections until ctx is done, dispatching each to handle.
func (d *Daemon) acceptLoop(ctx context.Context, ln net.Listener, handle func(context.Context, net.Conn)) {
	for {
		conn, err := ln.Accept()
		if err != nil {
			select {
			case <-ctx.Done():
				return
			default:
				// Listener closed or transient error; if ctx not done, log.
				if ctx.Err() == nil {
					d.logger.Printf("accept: %v", err)
				}
				return
			}
		}
		go handle(ctx, conn)
	}
}

// startMDNS launches avahi-based advertisement and discovery goroutines.
// If avahi tools are not installed both goroutines log a warning and exit
// cleanly — the daemon continues without mDNS.
func (d *Daemon) startMDNS(ctx context.Context) {
	selfFP := d.store.Fingerprint()

	go func() {
		if err := mdns.Advertise(ctx, d.name, d.port, selfFP); err != nil {
			d.logger.Printf("mdns: advertise: %v", err)
		}
	}()

	go func() {
		err := mdns.Browse(ctx, func(name, addr, fp string) {
			if fp == selfFP {
				return
			}
			d.nearbyMu.Lock()
			d.nearby[name] = ipc.NearbyInfo{Name: name, Addr: addr, Fingerprint: fp}
			d.nearbyMu.Unlock()
			peerName, trusted := d.store.IsTrusted(fp)
			if !trusted {
				return
			}
			if d.store.UpdateAddr(fp, addr) {
				d.logger.Printf("mDNS: updated addr for %s to %s", peerName, addr)
			}
		}, func(name string) {
			d.nearbyMu.Lock()
			delete(d.nearby, name)
			d.nearbyMu.Unlock()
		})
		if err != nil {
			d.logger.Printf("mdns: browse: %v", err)
		}
	}()
}

// refreshAddrViaMDNS runs a single active mDNS resolve and updates the stored
// address of any trusted peer it finds. It is used as a fallback when a direct
// dial fails (e.g. the peer changed IP on the same LAN): the continuous Browse
// loop is passive and may not have observed the new address yet, so we kick off
// one resolve pass on demand. Best-effort and bounded — errors are logged, not
// returned, and a missing avahi just no-ops.
//
// want is the fingerprint the caller cares about; the returned bool reports
// whether that peer answered, which is what separates "the phone is here but
// asleep" from "the phone is not on this network at all".
func (d *Daemon) refreshAddrViaMDNS(ctx context.Context, want string) (seen bool) {
	ctx, cancel := context.WithTimeout(ctx, 3*time.Second)
	defer cancel()
	selfFP := d.store.Fingerprint()
	err := mdns.ResolveOnce(ctx, func(name, addr, fp string) {
		if fp == selfFP {
			return
		}
		if _, trusted := d.store.IsTrusted(fp); !trusted {
			return
		}
		if want != "" && fp == want {
			seen = true
		}
		if d.store.UpdateAddr(fp, addr) {
			d.logger.Printf("mDNS: refreshed addr for %s to %s", name, addr)
		}
	})
	if err != nil {
		d.logger.Printf("mdns: resolve: %v", err)
	}
	return seen
}

// subscribe registers a new receive-event channel and returns it along with an
// unsubscribe func. The channel is buffered so a momentarily-busy subscriber
// doesn't stall broadcast; broadcast drops events when the buffer is full.
func (d *Daemon) subscribe() (<-chan ipc.Event, func()) {
	ch := make(chan ipc.Event, 32)
	d.subMu.Lock()
	d.subs[ch] = struct{}{}
	d.subMu.Unlock()
	return ch, func() {
		d.subMu.Lock()
		if _, ok := d.subs[ch]; ok {
			delete(d.subs, ch)
			close(ch)
		}
		d.subMu.Unlock()
	}
}

// broadcast delivers e to every subscriber without blocking: a subscriber whose
// buffer is full simply misses the event rather than stalling a transfer.
func (d *Daemon) broadcast(e ipc.Event) {
	d.subMu.Lock()
	for ch := range d.subs {
		select {
		case ch <- e:
		default:
		}
	}
	d.subMu.Unlock()
}

// advertiseAddr returns the host:port to put in Hello/pairing/status
// messages. If it was auto-detected and is still stuck on the loopback
// fallback, it re-detects first: the daemon commonly starts under systemd at
// login before the network is up, and without this every Hello (not just
// pairing) would keep telling peers "my address is 127.0.0.1" indefinitely.
// Once a real address is found the loopback check below makes this a no-op,
// so steady-state calls don't pay for a UDP dial.
func (d *Daemon) advertiseAddr() string {
	d.addrMu.RLock()
	addr := d.tcpAddr
	d.addrMu.RUnlock()
	if d.autoIP {
		if host, _, err := net.SplitHostPort(addr); err == nil && host == "127.0.0.1" {
			d.refreshAdvertiseAddr()
			d.addrMu.RLock()
			addr = d.tcpAddr
			d.addrMu.RUnlock()
		}
	}
	return addr
}

// refreshAdvertiseAddr re-detects the LAN IP when it was auto-detected
// (ADROP_ADVERTISE_IP unset) and updates tcpAddr if a real address is now
// found. An explicit ADROP_ADVERTISE_IP, or a previously found real address,
// is never overwritten with the loopback fallback.
func (d *Daemon) refreshAdvertiseAddr() {
	if !d.autoIP {
		return
	}
	ip := detectLANIP()
	if ip == "127.0.0.1" {
		return
	}
	d.addrMu.Lock()
	d.tcpAddr = net.JoinHostPort(ip, fmt.Sprint(d.port))
	d.addrMu.Unlock()
}

// detectLANIP finds a non-loopback IPv4 address to advertise in pairing.
func detectLANIP() string {
	// Dialing a public IP (no packets sent for UDP) reveals the preferred
	// outbound interface address.
	conn, err := net.Dial("udp", "8.8.8.8:80")
	if err == nil {
		defer conn.Close()
		if a, ok := conn.LocalAddr().(*net.UDPAddr); ok {
			return a.IP.String()
		}
	}
	addrs, _ := net.InterfaceAddrs()
	for _, a := range addrs {
		if ipnet, ok := a.(*net.IPNet); ok && !ipnet.IP.IsLoopback() {
			if v4 := ipnet.IP.To4(); v4 != nil {
				return v4.String()
			}
		}
	}
	return "127.0.0.1"
}

// Nearby lists the adrop devices mDNS announces on the LAN, paired ones
// marked, sorted by name.
func (d *Daemon) Nearby() []ipc.NearbyInfo {
	d.nearbyMu.Lock()
	out := make([]ipc.NearbyInfo, 0, len(d.nearby))
	for _, n := range d.nearby {
		_, n.Paired = d.store.IsTrusted(n.Fingerprint)
		out = append(out, n)
	}
	d.nearbyMu.Unlock()
	sort.Slice(out, func(i, j int) bool { return out[i].Name < out[j].Name })
	return out
}

// AddNearby records a device announced on the LAN by a discovery the daemon
// does not run itself (Android's NsdManager, through the embedded core).
func (d *Daemon) AddNearby(name, addr, fp string) {
	if fp == d.store.Fingerprint() {
		return
	}
	d.nearbyMu.Lock()
	d.nearby[name] = ipc.NearbyInfo{Name: name, Addr: addr, Fingerprint: fp}
	d.nearbyMu.Unlock()
	d.store.UpdateAddr(fp, addr)
	if _, paired := d.store.IsTrusted(fp); paired {
		d.kickQueue() // a paired device showed up: queued sends may go now
	}
}

// RemoveNearby forgets a device whose announcement went away.
func (d *Daemon) RemoveNearby(name string) {
	d.nearbyMu.Lock()
	delete(d.nearby, name)
	d.nearbyMu.Unlock()
}
