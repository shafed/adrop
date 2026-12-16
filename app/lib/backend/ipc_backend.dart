import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../l10n/l10n.dart';
import '../ui/paths.dart';
import 'arch_install.dart';
import 'backend.dart';
import 'models.dart';

/// The daemon's IPC (internal/ipc): newline-delimited JSON over the Unix
/// socket; a request, then responses until one has "done".
class IpcBackend implements Backend, CancellableFiles {
  /// [socket] overrides the daemon's socket path, [launchInstaller] what is
  /// done with a downloaded installer, [updateDir] where it must lie and
  /// [windows] which kind of paths these are (tests).
  IpcBackend({
    this.socket,
    Future<void> Function(String path, String sha256)? launchInstaller,
    String? updateDir,
    bool? windows,
  }) : windows = windows ?? Platform.isWindows,
       launchInstaller =
           launchInstaller ??
           ((windows ?? Platform.isWindows)
               ? _startInstaller
               : _installPackage),
       updateDir =
           updateDir ?? _defaultUpdateDir(windows ?? Platform.isWindows);

  final String? socket;

  /// Windows paths and the Windows installer; else Linux, where the daemon
  /// of the Arch package downloads the package.
  final bool windows;

  /// The daemon's download folder (Go's os.UserCacheDir()/adrop/update):
  /// the only place an installer is started from.
  final String updateDir;

  static String _defaultUpdateDir(bool windows) {
    final env = Platform.environment;
    if (windows) return '${env['LOCALAPPDATA'] ?? ''}\\adrop\\update';
    final xdg = env['XDG_CACHE_HOME'] ?? '';
    final cache = xdg.startsWith('/') ? xdg : '${env['HOME'] ?? ''}/.cache';
    return '$cache/adrop/update';
  }

  /// Installs the downloaded file. The default on Windows runs the installer
  /// silently and closes this window, which the installer replaces and
  /// starts again; on Linux it installs the Arch package ([ArchInstaller]),
  /// restarts the daemon, starts the new window and closes this one.
  final Future<void> Function(String path, String sha256) launchInstaller;

  /// The window of the Arch package (`/usr/bin/adrop-gui` resolves here):
  /// only it is replaced by `pacman -U`. A window of `make app-install`
  /// under a packaged daemon would install the package and stay old.
  static const packagedWindow = '/usr/lib/adrop/adrop-gui';

  static Future<void> _installPackage(String path, String sha256) {
    if (Platform.resolvedExecutable != packagedWindow) {
      throw BackendException(
        systemL10n().notArchWindow(Platform.resolvedExecutable),
      );
    }
    return ArchInstaller().install(path, sha256);
  }

  static Future<void> _startInstaller(String path, String _) async {
    await Process.start(path, [
      '/S',
      '/relaunch',
    ], mode: ProcessStartMode.detached);
    exit(0);
  }

  static String get socketPath {
    final env = Platform.environment;
    return env['ADROP_SOCKET'] ??
        (env['XDG_RUNTIME_DIR'] != null
            ? '${env['XDG_RUNTIME_DIR']}/adrop.sock'
            : '/tmp/adrop.sock');
  }

  /// Windows: the daemon listens on 127.0.0.1 and publishes the address and
  /// a token in %AppData%\adrop\ipc.json (internal/ipc/conn_tcp.go); the
  /// token goes first on every connection.
  static String get endpointFile =>
      Platform.environment['ADROP_IPC_FILE'] ??
      '${Platform.environment['APPDATA']}\\adrop\\ipc.json';

  Future<Socket> _connect() async {
    try {
      if (Platform.isWindows && socket == null) {
        final ep = jsonDecode(
          await File(endpointFile).readAsString(),
        ) as Map<String, dynamic>;
        final addr = ep['addr'] as String;
        final i = addr.lastIndexOf(':');
        final s = await Socket.connect(
          addr.substring(0, i),
          int.parse(addr.substring(i + 1)),
        );
        s.write('${ep['token']}\n');
        return s;
      }
      return await Socket.connect(
        InternetAddress(socket ?? socketPath, type: InternetAddressType.unix),
        0,
      );
    } on IOException {
      throw BackendException(systemL10n().daemonNotRunning);
    }
  }

  /// Streams the responses to one request; the stream ends after "done".
  Stream<Map<String, dynamic>> _stream(
    Map<String, dynamic> req, {
    Socket? keep,
  }) async* {
    final s = keep ?? await _connect();
    s.write('${jsonEncode(req)}\n');
    try {
      await for (final line
          in s
              .cast<List<int>>()
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        final r = jsonDecode(line) as Map<String, dynamic>;
        if ((r['err'] ?? '') != '') {
          throw BackendException(r['err'], code: r['code'] ?? '');
        }
        yield r;
        if (r['done'] == true) break;
      }
    } finally {
      s.destroy();
    }
  }

  Future<Map<String, dynamic>> _call(Map<String, dynamic> req) async {
    Map<String, dynamic> last = {};
    await for (final r in _stream(req)) {
      last = r;
    }
    return last;
  }

  @override
  Stream<AdropEvent> events() async* {
    await for (final r in _stream({'cmd': 'subscribe'})) {
      if (r['event'] != null) yield AdropEvent.fromJson(r['event']);
    }
    throw BackendException(systemL10n().daemonStopped);
  }

  @override
  Future<Status> status() async =>
      Status.fromJson((await _call({'cmd': 'status'}))['status'] ?? {});

  @override
  Future<String> version() async =>
      ((await _call({'cmd': 'status'}))['status']?['version'] ?? '') as String;

  @override
  Future<List<Device>> devices() async =>
      listOf((await _call({'cmd': 'devices'}))['devices'], Device.fromJson);

  @override
  Future<List<NearbyDevice>> nearby() async =>
      listOf((await _call({'cmd': 'nearby'}))['nearby'], NearbyDevice.fromJson);

  @override
  Future<void> rename(String target, String name) =>
      _call({'cmd': 'rename', 'target': target, 'name': name});

  @override
  Future<void> revoke(String target) =>
      _call({'cmd': 'revoke', 'target': target});

  @override
  PairSession showPairing() => _IpcPairSession(this);

  @override
  Future<String> pairUri(String uri) async =>
      (await _call({'cmd': 'pair-add', 'pair_uri': uri.trim()}))['line'] ?? '';

  @override
  Future<String> pairWith(String target) async {
    final r = await _call({'cmd': 'pair-with', 'target': target});
    return r['line'] ?? '';
  }

  @override
  Future<List<PairInfo>> pendingPairs() async => listOf(
    (await _call({'cmd': 'pair-pending'}))['pending'],
    PairInfo.fromJson,
  );

  @override
  Future<void> confirmPair(String id, bool ok) =>
      _call({'cmd': 'pair-confirm', 'id': id, 'ok': ok});

  @override
  Future<String> sendFiles(
    String target,
    List<String> paths,
    void Function(String) progress,
  ) => sendCancellableFiles('', target, paths, progress);

  @override
  Future<void> cancelFileSend(String id) => unqueue(id);

  @override
  Future<String> sendCancellableFiles(
    String id,
    String target,
    List<String> paths,
    void Function(String) progress,
  ) async {
    String result = '';
    await for (final r in _stream({
      'cmd': 'send-files',
      'id': id,
      'target': target,
      'files': paths,
    })) {
      final line = (r['line'] ?? '') as String;
      if (line.startsWith('queued: ')) {
        result = line.substring('queued: '.length);
      } else if (line.isNotEmpty) {
        progress(line);
      }
    }
    return result;
  }

  @override
  Future<String> sendText(
    String target,
    String? text, [
    void Function(String)? progress,
  ]) async {
    String result = '';
    await for (final r in _stream({
      'cmd': 'send-clipboard',
      'target': target,
      'text': ?text,
    })) {
      final line = (r['line'] ?? '') as String;
      if (r['done'] == true) {
        result = line;
      } else if (line.isNotEmpty) {
        progress?.call(line);
      }
    }
    return result;
  }

  @override
  Future<List<QueueItem>> queue() async =>
      listOf((await _call({'cmd': 'queue'}))['queue'], QueueItem.fromJson);

  @override
  Future<void> unqueue(String id) => _call({'cmd': 'unqueue', 'id': id});

  @override
  Future<String> ping(String target) async =>
      (await _call({'cmd': 'ping', 'target': target}))['line'] ?? '';

  @override
  Future<UpdateInfo> updateCheck() async => UpdateInfo.fromJson(
    (await _call({'cmd': 'update-check'}))['update'] ?? {},
  );

  /// The daemon downloads and verifies the installer (Windows) or the
  /// package (Arch; it refuses elsewhere), the window installs it: the
  /// daemon is one of the files replaced.
  @override
  Future<void> updateInstall() async {
    final r = await _call({'cmd': 'update-download'});
    final path = (r['update']?['path'] ?? '') as String;
    if (path.isEmpty) {
      throw BackendException(systemL10n().daemonNoInstaller);
    }
    // The answer comes over a local port: a process holding it must not
    // choose what this window starts.
    if (!inDir(path, updateDir, windows: windows)) {
      throw BackendException(systemL10n().installerNotInDir(updateDir, path));
    }
    await launchInstaller(path, (r['update']?['sha256'] ?? '') as String);
  }

  @override
  bool get canSendOwnClipboard => true;
}

/// pair-show holds the daemon's pairing window open while the connection is.
class _IpcPairSession implements PairSession {
  _IpcPairSession(IpcBackend b) {
    _sub = b
        ._stream({'cmd': 'pair-show'})
        .listen(
          (r) {
            final line = (r['line'] ?? '') as String;
            if (line.isNotEmpty) _lines.add(line);
          },
          onError: (Object e) => _lines.addError(e),
          onDone: _lines.close,
        );
  }

  final _lines = StreamController<String>();
  late final StreamSubscription<Map<String, dynamic>> _sub;

  @override
  Stream<String> get lines => _lines.stream;

  @override
  void close() {
    _sub.cancel();
    if (!_lines.isClosed) _lines.close();
  }
}
