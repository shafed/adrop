import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../backend/backend.dart';
import '../backend/models.dart';
import 'theme.dart';

/// Pairing by QR: this device's code to scan, and the other way round
/// (camera on the phone, a pasted URI anywhere).
class PairPage extends StatefulWidget {
  const PairPage({super.key, required this.backend});

  final Backend backend;

  @override
  State<PairPage> createState() => _PairPageState();
}

class _PairPageState extends State<PairPage> {
  late final PairSession _session;
  StreamSubscription<String>? _sub;
  String? _uri;
  String _status = 'Preparing the pairing code…';
  final _paste = TextEditingController();

  @override
  void initState() {
    super.initState();
    _session = widget.backend.showPairing();
    _sub = _session.lines.listen(
      (line) {
        if (!mounted) return;
        setState(() {
          if (line.startsWith('adrop://pair?d=')) {
            _uri = line;
            _status = 'Scan this QR with the device you want to pair.';
          } else {
            _status = line;
          }
        });
      },
      onError: (Object e) {
        if (mounted) setState(() => _status = '$e');
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    _session.close();
    _paste.dispose();
    super.dispose();
  }

  Future<void> _pair(String uri) async {
    setState(() => _status = 'Pairing…');
    String line;
    try {
      line = await widget.backend.pairUri(uri);
    } catch (e) {
      line = '$e';
    }
    if (mounted) setState(() => _status = line);
  }

  Future<void> _scan() async {
    final uri = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const _ScanPage()),
    );
    if (uri != null) _pair(uri);
  }

  bool get _waiting => _status.contains('Waiting');

  /// Status lines come from the backend; backticks are code quoting there.
  /// The command goes into its own block, "Waiting" into its own status.
  Widget _statusView() {
    final line = _status.replaceAll('`', '');
    final th = Theme.of(context).textTheme;
    final cmd = RegExp(r'(run\s+)?(adrop pair add \S+)').firstMatch(line);
    if (cmd != null) {
      var before = line
          .substring(0, cmd.start)
          .replaceAll(RegExp(r'\(?\s*\bor\s*$'), '')
          .trim();
      if (before.isNotEmpty && !RegExp(r'[.!:]$').hasMatch(before)) {
        before = '$before.';
      }
      final after = line
          .substring(cmd.end)
          .replaceAll(RegExp(r'Waiting[….]*'), '')
          .replaceAll(RegExp(r'^[\s).]*(on a peer)?[\s).]*'), '')
          .trim();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (before.isNotEmpty) Text(before, style: th.titleMedium),
          if (_uri != null) ...[
            const SizedBox(height: 14),
            Text(
              cmd.group(1) != null
                  ? 'Run on the other device:'
                  : 'Or on a peer:',
              style: th.bodySmall,
            ),
            const SizedBox(height: 6),
            Builder(
              builder: (_) {
                final full = 'adrop pair add $_uri';
                return CodeSnippet(
                  full,
                  trailing: IconButton(
                    tooltip: 'Copy command',
                    icon: const BrandIcon(BrandKind.copy, size: 22),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: full)),
                  ),
                );
              },
            ),
          ],
          if (after.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(after, style: th.bodyMedium),
          ],
        ],
      );
    }
    final rest = line.replaceAll(RegExp(r'\s*Waiting[….]*$'), '');
    if (rest.isEmpty) return const SizedBox.shrink();
    return Text(rest, style: th.titleMedium);
  }

  Widget _waitingRow() => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AdropTheme.tealBrand,
          backgroundColor: Theme.of(context).colorScheme.outline,
        ),
      ),
      const SizedBox(width: 10),
      Text(
        'Waiting…',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: const AdropBar(title: 'Pair a device'),
      body: PageBody(
        main: [
          const SizedBox(height: 20),
          _statusView(),
          const SizedBox(height: 16),
          Center(
            child: _uri == null
                ? const CircularProgressIndicator()
                : Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AdropTheme.rBig),
                      border: Border.all(color: scheme.outline, width: 1.5),
                    ),
                    padding: const EdgeInsets.all(18),
                    child: QrImageView(
                      data: _uri!,
                      size: 190,
                      padding: EdgeInsets.zero,
                      backgroundColor: Colors.white,
                    ),
                  ),
          ),
          if (_waiting) ...[const SizedBox(height: 14), _waitingRow()],
        ],
        side: [
          const SectionTitle('Pair with another device\'s code'),
          if (Platform.isAndroid)
            FilledButton.icon(
              onPressed: _scan,
              icon: const BrandIcon(BrandKind.scan),
              label: const Text('Scan QR'),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: _paste,
            decoration: InputDecoration(
              hintText: 'adrop://pair?d=…',
              suffixIcon: IconButton(
                icon: const BrandIcon(BrandKind.pair),
                onPressed: () => _pair(_paste.text),
              ),
            ),
            onSubmitted: _pair,
          ),
          const SizedBox(height: 16),
          Text(
            'Devices on the same network also appear under Nearby on the main screen: '
            'tap Pair there and compare the 6-digit codes.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _ScanPage extends StatefulWidget {
  const _ScanPage();

  @override
  State<_ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<_ScanPage> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Scan the pairing QR')),
    body: MobileScanner(
      onDetect: (capture) {
        for (final code in capture.barcodes) {
          final v = code.rawValue ?? '';
          if (!_done && v.startsWith('adrop://pair?d=')) {
            _done = true;
            Navigator.pop(context, v);
          }
        }
      },
    ),
  );
}

/// Tap pairing: both screens show the same 6 digits unless someone is in the
/// middle. The user confirms on each device.
class PairCodeDialog extends StatelessWidget {
  const PairCodeDialog({super.key, required this.info});

  final PairInfo info;

  @override
  Widget build(BuildContext context) {
    final code = '${info.code.substring(0, 3)} ${info.code.substring(3)}';
    final scheme = Theme.of(context).colorScheme;
    return AlertDialog(
      title: Text('Pair with ${info.name}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Check that the other screen shows the same code:'),
          const SizedBox(height: 16),
          SelectableText(
            code,
            style: Theme.of(context).textTheme.displayMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 4,
              color: scheme.tertiary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            info.fingerprint.substring(0, 16),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Codes match'),
        ),
      ],
    );
  }
}
