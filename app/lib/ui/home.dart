import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../backend/backend.dart';
import '../backend/channel_backend.dart';
import '../backend/models.dart';
import '../l10n/l10n.dart';
import 'devices.dart';
import 'pair.dart';
import 'paths.dart';
import 'queue.dart';
import 'settings.dart';
import 'share.dart';
import 'text_page.dart';
import 'theme.dart';

/// The one screen: where to send, what to send, what came in.
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.backend});

  final Backend backend;

  @override
  State<HomePage> createState() => _HomePageState();
}

class Received {
  Received(this.peer, this.name, this.path, this.at);
  final String peer;
  final String name;
  final String path;
  final DateTime at;
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  Backend get b => widget.backend;

  List<Device> _devices = [];
  bool _devicesLoaded = false; // until then, an empty list says nothing
  List<NearbyDevice> _nearby = [];
  List<QueueItem> _queue = [];
  String? _target;
  String? _daemonDown;

  // Outgoing batch.
  List<String> _staged = [];
  bool _sending = false;

  /// A text or clipboard send is under way: the button shows it and takes
  /// no second tap. Outside the LAN it waits for a direct channel, seconds.
  bool _sendingText = false;

  /// What that send carries, for the button: "text" or "clipboard" (a key,
  /// worded at build time).
  String _sendingWhat = 'text';

  /// The route the running send is trying, from its progress lines.
  String? _sendStage;

  /// The file the running send is on and how far it is, from lines like
  /// "a.txt: 45%".
  String? _sendFile;
  int? _sendPct;

  /// With several files: which one of how many ("2/3"); _sendPct is then
  /// the whole send's percentage.
  String? _sendNth;

  static final _pctLine = RegExp(
    r'^(.*): (\d{1,3})%(?: · (\d+/\d+) · (\d{1,3})%)?$',
  );

  void _onSendLine(String line) {
    final m = _pctLine.firstMatch(line);
    if (m != null) {
      _sendFile = m.group(1);
      _sendNth = m.group(3);
      _sendPct = int.parse(m.group(4) ?? m.group(2)!).clamp(0, 100);
      _sendStage = null;
    } else {
      _sendStage = line;
    }
  }

  void _clearSendLine() {
    _sendStage = null;
    _sendFile = null;
    _sendNth = null;
    _sendPct = null;
  }

  bool _sentStaged = false;
  String _outLine = '';
  String? _outError;
  bool _errOpen = false;

  // Incoming session.
  String? _inTitle;
  double? _inProgress;
  final List<Received> _history = [];

  final _text = TextEditingController();
  StreamSubscription<AdropEvent>? _events;
  Timer? _poll;
  final Set<String> _answering = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _subscribe();
    _text.addListener(() => setState(() {}));
    _poll = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
    HardwareKeyboard.instance.addHandler(_onKey);
    if (b is ChannelBackend) _takeShared();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _events?.cancel();
    _retry?.cancel();
    _poll?.cancel();
    _text.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
      if (b is ChannelBackend) _takeShared();
    }
  }

  Future<void> _takeShared() async {
    final shared = await (b as ChannelBackend).takeShared();
    if (shared.isNotEmpty) _stage(shared, sendNow: false);
  }

  /// Listens to the daemon's events; a stream that fails or ends is tried
  /// again in 3 s, once per failure (an error also ends it: cancelOnError,
  /// so onDone does not schedule a second retry), and never after dispose.
  void _subscribe() {
    _retry?.cancel();
    if (!mounted) return;
    _events?.cancel();
    _events = b.events().listen(
      _onEvent,
      onError: (Object e) {
        if (mounted) setState(() => _daemonDown = '$e');
        _resubscribe();
      },
      onDone: _resubscribe,
      cancelOnError: true,
    );
  }

  Timer? _retry;

  void _resubscribe() {
    _retry?.cancel();
    if (mounted) _retry = Timer(const Duration(seconds: 3), _subscribe);
  }

  Future<void> _refresh() async {
    try {
      final devices = await b.devices();
      final nearby = await b.nearby();
      final queue = await b.queue();
      if (!mounted) return;
      setState(() {
        _daemonDown = null;
        _devices = devices;
        _devicesLoaded = true;
        _nearby = nearby.where((n) => !n.paired).toList();
        _queue = queue;
        if (_target == null || !devices.any((d) => d.name == _target)) {
          _target = devices.isEmpty ? null : devices.first.name;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _daemonDown = '$e');
    }
  }

  void _onEvent(AdropEvent e) {
    switch (e.kind) {
      case 'recv-start':
        setState(() {
          _inTitle = context.l10n.receivingFiles(e.count, e.peer);
          _inProgress = 0;
        });
      case 'recv-progress':
        if (e.total > 0) setState(() => _inProgress = e.bytesDone / e.total);
      case 'recv-file-done':
        setState(
          () => _history.insert(
            0,
            Received(e.peer, e.file, e.path, DateTime.now()),
          ),
        );
      case 'recv-done':
        setState(() {
          _inTitle = null;
          _inProgress = null;
          if (e.file == 'clipboard') {
            _history.insert(
              0,
              Received(e.peer, 'clipboard', '', DateTime.now()),
            );
          }
        });
      case 'recv-error':
        setState(() {
          _inTitle = context.l10n.receivingFailed(e.peer, e.err);
          _inProgress = null;
        });
      case 'shared':
        // Shared into the app while it is open (Android onNewIntent).
        if (b is ChannelBackend) _takeShared();
      case 'pair-request':
        if (e.pair != null) _answerPairing(e.pair!);
      case 'pair-done' ||
          'pair-error' ||
          'paired' ||
          'queue-sent' ||
          'queue-error':
        _refresh();
    }
  }

  /// Empties the Received list after asking; the files stay on disk.
  Future<void> _clearHistory() async {
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.clearReceivedTitle),
        content: Text(l.clearReceivedBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.clear),
          ),
        ],
      ),
    );
    if (ok == true && mounted) setState(_history.clear);
  }

  Future<void> _answerPairing(PairInfo p) async {
    if (!_answering.add(p.id)) return;
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PairCodeDialog(info: p),
    );
    try {
      await b.confirmPair(p.id, ok ?? false);
      _toast(ok == true ? l.pairedWithToast(p.name) : l.pairingDeclined);
    } catch (e) {
      _toast('$e');
    }
    _answering.remove(p.id);
    _refresh();
  }

  void _toast(String s) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
    }
  }

  void _stage(List<String> paths, {bool sendNow = true}) {
    setState(() {
      _staged = paths;
      _sentStaged = false;
      _sendNext = false;
      _outError = null;
      _errOpen = false;
      _outLine = '';
    });
    if (sendNow) _sendStaged();
  }

  /// A batch staged to go at once while another was being sent: it goes when
  /// that send ends.
  bool _sendNext = false;

  /// Sends the staged batch; true when it went (or was queued). A batch
  /// staged meanwhile replaces it on screen and is not marked sent by it.
  Future<bool> _sendStaged() async {
    final target = _target;
    final batch = _staged;
    if (target == null || batch.isEmpty) return false;
    final l = context.l10n;
    if (_sending) {
      _sendNext = true;
      return false;
    }
    setState(() {
      _sending = true;
      _outError = null;
      // The button shows where the send is; the line under the files keeps
      // only its result.
      _outLine = '';
      _clearSendLine();
    });
    var ok = false;
    try {
      final queued = await b.sendFiles(target, batch, (line) {
        if (mounted) setState(() => _onSendLine(line));
      });
      ok = true;
      if (!mounted) return ok;
      if (identical(_staged, batch)) {
        setState(() {
          _outLine = queued.isEmpty
              ? l.sentItems(batch.length, target)
              : l.queuedLine(queued);
          _sentStaged = true;
        });
      }
      if (queued.isNotEmpty) _refresh();
    } catch (e) {
      if (!mounted) return ok;
      if (identical(_staged, batch)) {
        setState(() => _outError = '$e');
      } else {
        _toast(l.sendingItemsFailed(batch.length, '$e'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _sending = false;
          _clearSendLine();
        });
      }
    }
    if (mounted && _sendNext) {
      _sendNext = false;
      if (!_sentStaged) _sendStaged();
    }
    return ok;
  }

  Future<void> _chooseFiles() async {
    final files = await openFiles();
    if (files.isNotEmpty) {
      _stage(files.map((f) => f.path).toList(), sendNow: desktop);
    }
  }

  Future<void> _choosePhotos() async {
    final photos = await ImagePicker().pickMultiImage();
    if (photos.isNotEmpty) {
      _stage(photos.map((f) => f.path).toList(), sendNow: false);
    }
  }

  Future<void> _chooseFolder() async {
    // On Android the system picker gives a tree URI, not a path: the app
    // copies the folder into its cache and returns that.
    final dir = b is ChannelBackend
        ? await (b as ChannelBackend).pickFolder()
        : await getDirectoryPath();
    if (dir != null) _stage([dir], sendNow: desktop);
  }

  Future<void> _takePhoto() async {
    final photo = await ImagePicker().pickImage(source: ImageSource.camera);
    if (photo != null) _stage([photo.path], sendNow: false);
  }

  /// Ctrl+V anywhere but in a text field sends copied file paths, like the
  /// window this replaces.
  bool _onKey(KeyEvent e) {
    // Esc goes back from the pairing, devices and queue pages, as it closed
    // those dialogs in the window this replaces. Dialogs on top are left to
    // themselves: a pairing request must be answered, not declined by Esc.
    if (e is KeyDownEvent &&
        e.logicalKey == LogicalKeyboardKey.escape &&
        ModalRoute.of(context)?.isCurrent != true) {
      Route<dynamic>? top;
      Navigator.of(context).popUntil((r) {
        top = r; // the predicate holds at once: this only reads the top
        return true;
      });
      if (top is! PageRoute) return false;
      Navigator.of(context).maybePop();
      return true;
    }
    if (e is! KeyDownEvent ||
        e.logicalKey != LogicalKeyboardKey.keyV ||
        !HardwareKeyboard.instance.isControlPressed) {
      return false;
    }
    final focused = FocusManager.instance.primaryFocus?.context?.widget;
    if (focused is EditableText || ModalRoute.of(context)?.isCurrent != true) {
      return false;
    }
    _pastePaths();
    return true;
  }

  /// Ctrl+V: a file path (or file:// URI) on the clipboard is sent at once;
  /// on the PC, any other clipboard content is sent as the clipboard.
  Future<void> _pastePaths() async {
    final l = context.l10n;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final paths = <String>[];
    for (var line in (data?.text ?? '').split('\n')) {
      line = line.trim();
      if (line.startsWith('file://')) {
        try {
          line = Uri.parse(line).toFilePath();
        } on FormatException {
          continue;
        }
      }
      if (line.isNotEmpty &&
          FileSystemEntity.typeSync(line) != FileSystemEntityType.notFound) {
        paths.add(line);
      }
    }
    if (paths.isEmpty) {
      if (b.canSendOwnClipboard) {
        _sendClipboard();
      } else {
        _toast(l.noPathOnClipboard);
      }
      return;
    }
    _stage(paths);
  }

  bool get desktop => !Platform.isAndroid;

  bool get _hasStaged => _staged.isNotEmpty && !_sentStaged;

  /// The one Send button: the staged files and the typed text go together;
  /// with neither, the PC sends its own clipboard.
  Future<void> _send() async {
    final hasText = _text.text.isNotEmpty;
    final hadFiles = _hasStaged;
    // The text goes with the files: not when they failed.
    if (hadFiles && !await _sendStaged()) return;
    if (hasText || (!hadFiles && b.canSendOwnClipboard)) {
      await _sendTextOrClipboard(_text.text);
    }
  }

  String get _sendLabel {
    final l = context.l10n;
    final text = _text.text.isNotEmpty;
    if (_hasStaged && text) return l.sendFilesAndText;
    if (_hasStaged) return l.sendItems(_staged.length);
    if (text) return l.sendText;
    return b.canSendOwnClipboard ? l.sendClipboard : l.addFilesOrText;
  }

  bool get _canSend =>
      _target != null &&
      !_sending &&
      !_sendingText &&
      (_hasStaged || _text.text.isNotEmpty || b.canSendOwnClipboard);

  String get _textHint => b.canSendOwnClipboard
      ? context.l10n.textOrEmptyForClipboard
      : context.l10n.textToSend;

  /// The Clipboard field on a whole page; its Send is this page's Send.
  Future<void> _openTextPage() async {
    final send = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => TextPage(
          controller: _text,
          hint: _textHint,
          canSend: () => _canSend,
          sendLabel: () => _target == null
              ? context.l10n.selectDeviceFirst
              : '$_sendLabel → $_target',
        ),
      ),
    );
    if (send == true && mounted && _canSend) await _send();
  }

  /// Sends this PC's clipboard, as the "Send clipboard" button does with an
  /// empty text field.
  Future<void> _sendClipboard() => _sendTextOrClipboard('');

  Future<void> _sendTextOrClipboard(String text) async {
    final target = _target;
    final l = context.l10n;
    if (target == null) {
      _toast(l.noDeviceSelected);
      return;
    }
    // Empty means "this PC's clipboard" only where the app can read one; on
    // the phone it would wipe the clipboard of the device it goes to.
    if (text.isEmpty && !b.canSendOwnClipboard) {
      _toast(l.typeTextFirst);
      return;
    }
    if (_sendingText) return;
    setState(() {
      _sendingText = true;
      _sendingWhat = text.isEmpty ? 'clipboard' : 'text';
      _clearSendLine();
    });
    try {
      final how = await b.sendText(
        target,
        b.canSendOwnClipboard && text.isEmpty ? null : text,
        (line) {
          if (mounted) setState(() => _onSendLine(line));
        },
      );
      _toast(how);
      if (text.isNotEmpty) _text.clear();
      _refresh();
    } catch (e) {
      _toast('$e');
    } finally {
      if (mounted) {
        setState(() {
          _sendingText = false;
          _clearSendLine();
        });
      }
    }
  }

  Future<void> _pairWith(NearbyDevice n) async {
    _toast(context.l10n.pairingWithCompare(n.name));
    try {
      _toast(await b.pairWith(n.name));
    } catch (e) {
      _toast('$e');
    }
    _refresh();
  }

  /// On Windows the daemon is started detached: it runs for good, so waiting
  /// for it to exit (Process.run) would never end. It is looked for where
  /// the installer puts it, not only on PATH.
  Future<void> _startDaemon() async {
    final l = context.l10n;
    try {
      if (Platform.isWindows) {
        final exe = daemonExe(
          Platform.resolvedExecutable,
          (p) => File(p).existsSync(),
        );
        await Process.start(exe, ['daemon'], mode: ProcessStartMode.detached);
      } else {
        final r = await Process.run('systemctl', ['--user', 'start', 'adrop']);
        if (r.exitCode != 0) _toast('systemctl: ${'${r.stderr}'.trim()}');
      }
    } on ProcessException catch (e) {
      _toast(l.cannotStartDaemon(e.executable, e.message));
    }
    await Future.delayed(const Duration(seconds: 1));
    if (!mounted) return;
    _refresh();
    _subscribe();
  }

  /// A device to send to. The chosen one is a heavy teal tile with a white
  /// check stroke, as the app icon is; the others are quiet white tiles.
  Widget _deviceTile(Device d) {
    final s = Theme.of(context).colorScheme;
    final on = d.name == _target;
    final radius = BorderRadius.circular(AdropTheme.rBig);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: on ? AdropTheme.brandGradient : null,
          color: on ? null : s.surfaceContainerHighest,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: () => setState(() => _target = d.name),
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 18,
                vertical: on ? 18 : 14,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.name,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: on ? Colors.white : null,
                                fontSize: on ? 18 : null,
                                fontWeight: on ? FontWeight.w800 : null,
                              ),
                        ),
                        if (d.addr.isNotEmpty)
                          Text(
                            d.addr,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: on ? Colors.white70 : null),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  on
                      ? Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: Color(0x33FFFFFF),
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: const BrandIcon(
                            BrandKind.check,
                            size: 26,
                            color: Colors.white,
                          ),
                        )
                      : Container(
                          width: 28,
                          height: 28,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: s.outline, width: 2),
                          ),
                        ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Nearby devices: a plain list, rows split by a hairline, no cards.
  Widget _nearbyList() {
    final s = Theme.of(context).colorScheme;
    return Column(
      children: [
        for (var i = 0; i < _nearby.length; i++) ...[
          if (i > 0) Divider(height: 1, color: s.outlineVariant),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              children: [
                BrandIcon(
                  _isThisPc(_nearby[i]) ? BrandKind.monitor : BrandKind.nearby,
                  size: 28,
                  color: s.onSurfaceVariant,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _nearby[i].name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        _nearby[i].addr,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (_isThisPc(_nearby[i]))
                  Text(
                    context.l10n.thisPc,
                    style: TextStyle(
                      color: s.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  )
                else
                  TextButton.icon(
                    onPressed: () => _pairWith(_nearby[i]),
                    icon: const BrandIcon(BrandKind.pair, size: 20),
                    label: Text(context.l10n.pair),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _empty(String title, String? sub) {
    final s = Theme.of(context).colorScheme;
    return Panel(
      role: PanelRole.self,
      child: Row(
        children: [
          TrayGlyph(
            size: 48,
            color: AdropTheme.tealBrand.withValues(alpha: 0.75),
            stroke: 0.1,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                if (sub != null)
                  Text(
                    sub,
                    style: TextStyle(color: s.onSurfaceVariant, fontSize: 13.5),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = Theme.of(context).colorScheme;
    final noTarget = _target == null;
    final canAttach = !noTarget && !_sending;
    final width = MediaQuery.sizeOf(context).width;
    final wide =
        width >= 700 &&
        _captionsFit([
          if (_queue.isNotEmpty) l.queue,
          l.pair,
          l.devices,
          l.share,
          l.settings,
        ], width < pageMaxWidth(context) ? width : pageMaxWidth(context));
    final twoCols = width >= 900;
    final sendTo = <Widget>[
      if (_daemonDown != null) ...[const SizedBox(height: 12), _daemonCard()],
      if (_inTitle != null) ...[const SizedBox(height: 12), _receiveCard()],
      SectionTitle(l.sendTo, tray: true),
      if (_devicesLoaded && _devices.isEmpty)
        _empty(l.noPairedDevicesYet, l.pairOneBelow),
      for (final d in _devices) _deviceTile(d),
    ];
    final nearby = <Widget>[
      if (_nearby.isNotEmpty || _devicesLoaded) _section(l.nearby),
      if (_nearby.isEmpty && _devicesLoaded)
        _empty(l.nothingNearby, l.nearbyShowUpHere),
      if (_nearby.isNotEmpty) _nearbyList(),
    ];
    final attach = <Widget>[
      _section(l.attach),
      Row(
        children: [
          _attach(BrandKind.files, l.files, canAttach ? _chooseFiles : null),
          if (!desktop) ...[
            const SizedBox(width: 8),
            _attach(
              BrandKind.gallery,
              l.gallery,
              canAttach ? _choosePhotos : null,
            ),
            const SizedBox(width: 8),
            _attach(BrandKind.camera, l.camera, canAttach ? _takePhoto : null),
          ],
          const SizedBox(width: 8),
          _attach(BrandKind.folder, l.folder, canAttach ? _chooseFolder : null),
        ],
      ),
      if (noTarget)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            l.selectDeviceToAttach,
            style: TextStyle(fontSize: 13, color: s.onSurfaceVariant),
          ),
        ),
      if (desktop)
        _DropZone(
          enabled: _target != null && !_sending,
          tall: twoCols,
          onFiles: (paths) => _stage(paths),
        ),
      if (_staged.isNotEmpty || _outLine.isNotEmpty || _outError != null) ...[
        const SizedBox(height: 12),
        _outCard(),
      ],
    ];
    final textField = <Widget>[
      _section(l.clipboard),
      TextField(
        controller: _text,
        minLines: twoCols ? 3 : (_text.text.isEmpty ? 1 : 2),
        maxLines: 6,
        decoration: InputDecoration(
          hintText: _textHint,
          suffixIcon: IconButton(
            tooltip: l.openFullScreen,
            icon: const Icon(Icons.open_in_full),
            onPressed: _openTextPage,
          ),
        ),
      ),
    ];
    final received = <Widget>[
      if (_history.isNotEmpty) ...[
        SectionTitle(
          l.received,
          trailing: TextButton(
            key: const Key('clear-history'),
            onPressed: _clearHistory,
            child: Text(l.clear),
          ),
        ),
        for (final r in _history)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Panel(
              onTap: r.path.isEmpty ? null : () => _open(r.path),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  IconTile(
                    r.path.isEmpty ? BrandKind.clipboard : BrandKind.doc,
                    size: 36,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.path.isEmpty ? l.receivedClipboard : r.name,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          l.receivedFrom(
                            r.peer,
                            TimeOfDay.fromDateTime(r.at).format(context),
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ];
    const pad = EdgeInsets.fromLTRB(16, 4, 16, 24);
    final Widget body = twoCols
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ListView(padding: pad, children: [...sendTo, ...nearby]),
              ),
              Expanded(
                // Send sits under the Clipboard it sends, in the same column.
                child: ListView(
                  padding: pad,
                  children: [
                    ...attach,
                    ...textField,
                    const SizedBox(height: 18),
                    _sendButton(),
                    ...received,
                  ],
                ),
              ),
            ],
          )
        : ListView(
            padding: pad,
            // Target, then what to send and Send itself in the first view;
            // Nearby and Received follow.
            children: [
              ...sendTo,
              ...attach,
              ...textField,
              ...nearby,
              ...received,
            ],
          );
    return Scaffold(
      appBar: AdropBar(
        logo: true,
        actions: [
          if (_queue.isNotEmpty)
            _barAction(
              wide,
              l.waitingToSend,
              l.queue,
              Badge(
                label: Text('${_queue.length}'),
                child: const BrandIcon(BrandKind.queue),
              ),
              () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => QueuePage(backend: b)),
              ).then((_) => _refresh()),
            ),
          _barAction(
            wide,
            l.pairADevice,
            l.pair,
            const BrandIcon(BrandKind.qr),
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => PairPage(backend: b)),
            ).then((_) => _refresh()),
          ),
          _barAction(
            wide,
            l.devices,
            l.devices,
            const BrandIcon(BrandKind.devices),
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => DevicesPage(backend: b)),
            ).then((_) => _refresh()),
          ),
          _barAction(
            wide,
            l.shareAdrop,
            l.share,
            const BrandIcon(BrandKind.share),
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SharePage(backend: b)),
            ),
          ),
          _barAction(
            wide,
            l.settings,
            l.settings,
            const BrandIcon(BrandKind.settings),
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => SettingsPage(backend: b)),
            ),
          ),
        ],
      ),
      body: Column560(maxWidth: pageMaxWidth(context), child: body),
      bottomNavigationBar: twoCols
          ? null
          : Container(
              color: s.surface,
              child: SafeArea(
                top: false,
                child: Column560(
                  shrink: true,
                  maxWidth: pageMaxWidth(context),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [_sendButton()],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  /// This PC advertising itself: a loopback host.
  bool _isThisPc(NearbyDevice n) =>
      n.addr.startsWith('127.0.0.1') ||
      n.addr.startsWith('localhost') ||
      n.addr.startsWith('[::1]');

  /// Whether the bar's actions fit with their [captions] in a bar [barWidth]
  /// wide, the logo shrinking to make room. Not always in a window between
  /// a phone's width and two columns (the Russian captions with the queue
  /// action): the actions then go as icons, as on a phone.
  bool _captionsFit(List<String> captions, double barWidth) {
    final style = Theme.of(context).textButtonTheme.style?.textStyle
        ?.resolve(const {});
    // The bar's edges (16 + 8); each action: 4 before it, and the button's
    // padding, icon and gap around the caption (54).
    var need = 24.0;
    for (final c in captions) {
      final p = TextPainter(
        text: TextSpan(text: c, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      need += 58 + p.width;
      p.dispose();
    }
    return need <= barWidth;
  }

  /// Header action: icon plus a caption on a wide window, icon with a
  /// tooltip on a narrow one. White on the teal bar.
  Widget _barAction(
    bool wide,
    String tooltip,
    String label,
    Widget icon,
    VoidCallback onTap,
  ) => wide
      ? Padding(
          padding: const EdgeInsets.only(left: 4),
          child: TextButton.icon(
            onPressed: onTap,
            icon: icon,
            label: Text(label),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 40),
            ),
          ),
        )
      : IconButton(
          tooltip: tooltip,
          icon: icon,
          color: Colors.white,
          style: IconButton.styleFrom(foregroundColor: Colors.white),
          onPressed: onTap,
        );

  /// The one primary action. Active: the icon's teal tile with the falling
  /// arrow. Sending: the same tile with a spinner. Cannot act: a flat dim
  /// slab, no gradient, no shadow, low-contrast text with the reason.
  Widget _sendButton() {
    final l = context.l10n;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final noTarget = _target == null;
    final busy = _sending || _sendingText;
    final lit = _canSend || busy;
    final target = _target ?? '';
    final pct = _sending ? _sendPct : null;
    // The second line: the file and its percentage, else the route.
    final detail = !busy
        ? null
        : pct != null
        ? _sendNth != null
              ? '$_sendNth · $_sendFile · $pct%'
              : '$_sendFile · $pct%'
        : _sendStage != null
        ? (_sendStage!.endsWith('…') ? _sendStage! : '$_sendStage…')
        : null;
    final label = noTarget
        ? l.selectDeviceFirst
        : _sending
        ? l.sendingItems(_staged.length, target)
        : busy
        ? (_sendingWhat == 'clipboard'
              ? l.sendingClipboard(target)
              : l.sendingText(target))
        : _canSend
        ? '$_sendLabel → $_target'
        : _sendLabel;
    final dimFill = dark ? const Color(0xFF0E3138) : const Color(0xFFCBDADD);
    final dimInk = dark ? const Color(0xFF7FA8AE) : const Color(0xFF486066);
    final fg = lit ? Colors.white : dimInk;
    final radius = BorderRadius.circular(AdropTheme.rBig);
    return Semantics(
      button: true,
      enabled: _canSend,
      child: Container(
        width: double.infinity,
        constraints: BoxConstraints(minHeight: lit ? 62 : 52),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: lit ? AdropTheme.brandGradient : null,
          color: lit ? null : dimFill,
          boxShadow: _canSend
              ? [
                  BoxShadow(
                    color: AdropTheme.tealDeep.withValues(alpha: 0.35),
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ]
              : null,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: _canSend ? _send : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (busy)
                        const Padding(
                          padding: EdgeInsets.all(7),
                          child: SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 3.5,
                              strokeCap: StrokeCap.round,
                              color: Colors.white,
                              backgroundColor: Color(0x44FFFFFF),
                            ),
                          ),
                        )
                      else
                        TrayGlyph(
                          size: lit ? 40 : 28,
                          color: fg,
                          stroke: 0.1,
                          shadow: _canSend,
                        ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: fg,
                            fontWeight: lit ? FontWeight.w800 : FontWeight.w600,
                            fontSize: lit ? 17 : 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (detail != null)
                    Text(
                      detail,
                      key: const Key('send-detail'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xDDFFFFFF),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  if (pct != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 2, 8, 4),
                      child: LinearProgressIndicator(
                        key: const Key('send-progress'),
                        value: pct / 100,
                        minHeight: 4,
                        borderRadius: BorderRadius.circular(2),
                        color: Colors.white,
                        backgroundColor: const Color(0x44FFFFFF),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _attach(BrandKind icon, String label, VoidCallback? onTap) => Expanded(
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 60),
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AdropTheme.rCard),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandIcon(icon, size: 26),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 13)),
        ],
      ),
    ),
  );

  Future<void> _open(String path) async {
    final l = context.l10n;
    if (b is ChannelBackend) {
      await (b as ChannelBackend).open(path);
    } else {
      try {
        await Process.run(Platform.isWindows ? 'explorer' : 'xdg-open', [path]);
      } on ProcessException catch (e) {
        _toast(l.cannotOpen(path, e.message));
      }
    }
  }

  Widget _section(String title) => SectionTitle(title);

  Widget _daemonCard() => Panel(
    color: Theme.of(context).colorScheme.errorContainer,
    child: Row(
      children: [
        BrandIcon(
          BrandKind.powerOff,
          color: Theme.of(context).colorScheme.onErrorContainer,
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            _daemonDown!,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onErrorContainer,
            ),
          ),
        ),
        if (!Platform.isAndroid) ...[
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _startDaemon,
            child: Text(context.l10n.startDaemon),
          ),
        ],
      ],
    ),
  );

  Widget _receiveCard() => Panel(
    selected: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_inTitle!, style: Theme.of(context).textTheme.titleMedium),
        if (_inProgress != null) ...[
          const SizedBox(height: 10),
          LinearProgressIndicator(value: _inProgress),
        ],
      ],
    ),
  );

  Widget _outCard() => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final p in _staged.take(5))
          Text(
            fileName(p),
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        if (_staged.length > 5) Text(context.l10n.andMore(_staged.length - 5)),
        if (_sending)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: LinearProgressIndicator(),
          ),
        if (_outLine.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_outLine, style: Theme.of(context).textTheme.bodySmall),
          ),
        if (_outError != null) _errorStrip(),
      ],
    ),
  );

  static String _shortErr(String e) {
    var t = e.trim().split('\n').first;
    t = t.replaceFirst(
      RegExp(r'^(Exception|Bad state|StateError|PlatformException)[:(]\s*'),
      '',
    );
    return t.length > 80 ? '${t.substring(0, 80)}…' : t;
  }

  /// A short failure line: icon, one reason, Retry; the full text is behind
  /// Details. It sits with the staged files and leaves the text field alone.
  Widget _errorStrip() {
    final s = Theme.of(context).colorScheme;
    final full = _outError!.trim();
    final short = _shortErr(full);
    final more = full != short;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: s.errorContainer,
        borderRadius: BorderRadius.circular(AdropTheme.rButton),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BrandIcon(BrandKind.alert, size: 22, color: s.onErrorContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  short,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: s.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _sendStaged,
                style: TextButton.styleFrom(
                  foregroundColor: s.onErrorContainer,
                ),
                icon: const BrandIcon(BrandKind.refresh, size: 20),
                label: Text(context.l10n.retry),
              ),
            ],
          ),
          if (more)
            InkWell(
              onTap: () => setState(() => _errOpen = !_errOpen),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 2, 8, 4),
                child: Text(
                  _errOpen ? context.l10n.hideDetails : context.l10n.details,
                  style: TextStyle(
                    color: s.onErrorContainer,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    decoration: TextDecoration.underline,
                  ),
                ),
              ),
            ),
          if (more && _errOpen)
            Container(
              constraints: const BoxConstraints(maxHeight: 110),
              padding: const EdgeInsets.fromLTRB(32, 0, 12, 4),
              child: SingleChildScrollView(
                child: SelectableText(
                  full,
                  style: TextStyle(color: s.onErrorContainer, fontSize: 12.5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The drop target: the icon's tray. While files are dragged over it the
/// arrow falls into the tray, again and again.
class _DropZone extends StatefulWidget {
  const _DropZone({
    required this.enabled,
    required this.onFiles,
    this.tall = false,
  });
  final bool enabled;
  final bool tall;
  final void Function(List<String>) onFiles;

  @override
  State<_DropZone> createState() => _DropZoneState();
}

class _DropZoneState extends State<_DropZone>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  bool _over = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _hover(bool v) {
    if (_over == v) return;
    setState(() => _over = v);
    if (v) {
      _c.repeat(reverse: true);
    } else {
      _c.animateTo(0, duration: const Duration(milliseconds: 200));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    final dark = s.brightness == Brightness.dark;
    final active = _over && widget.enabled;
    Widget glyph(double size) => AnimatedBuilder(
      animation: _c,
      builder: (_, _) => TrayGlyph(
        size: size,
        color: AdropTheme.tealBrand,
        stroke: 0.1,
        drop: Curves.easeIn.transform(_c.value) * 0.1,
      ),
    );
    List<Widget> label(bool center) => [
      Text(
        active ? context.l10n.letGoToSend : context.l10n.dropFilesHere,
        textAlign: center ? TextAlign.center : null,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 2),
      Text(
        context.l10n.ctrlVHint,
        textAlign: center ? TextAlign.center : null,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: DropTarget(
        onDragEntered: (_) => _hover(true),
        onDragExited: (_) => _hover(false),
        onDragDone: (d) {
          _hover(false);
          if (widget.enabled) {
            widget.onFiles(d.files.map((f) => f.path).toList());
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          constraints: BoxConstraints(minHeight: widget.tall ? 260 : 0),
          padding: EdgeInsets.symmetric(
            horizontal: 18,
            vertical: widget.tall ? 24 : 14,
          ),
          decoration: BoxDecoration(
            color: active
                ? (dark ? const Color(0xFF0F4C57) : const Color(0xFFC3E3E7))
                : AdropTheme.tealBrand.withValues(alpha: dark ? 0.16 : 0.12),
            border: active
                ? Border.all(color: AdropTheme.tealBrand, width: 2.5)
                : null,
            borderRadius: BorderRadius.circular(AdropTheme.rBig),
          ),
          child: widget.tall
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    glyph(130),
                    const SizedBox(height: 8),
                    ...label(true),
                  ],
                )
              : Row(
                  children: [
                    glyph(72),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: label(false),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
