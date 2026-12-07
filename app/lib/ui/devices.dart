import 'dart:io';

import 'package:flutter/material.dart';

import '../backend/backend.dart';
import '../backend/models.dart';
import 'pair.dart';
import 'theme.dart';

/// Paired devices: rename, revoke, ping over Reticulum.
class DevicesPage extends StatefulWidget {
  const DevicesPage({super.key, required this.backend});

  final Backend backend;

  @override
  State<DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<DevicesPage> {
  List<Device> _devices = [];
  Status? _status;
  String _line = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = await widget.backend.devices();
      final s = await widget.backend.status();
      if (!mounted) return;
      setState(() {
        _devices = d;
        _status = s;
      });
    } catch (e) {
      if (mounted) setState(() => _line = '$e');
    }
  }

  Future<void> _do(Future<Object?> Function() f, String ok) async {
    String line;
    try {
      final r = await f();
      line = r is String && r.isNotEmpty ? r : ok;
    } catch (e) {
      line = '$e';
    }
    if (!mounted) return;
    setState(() => _line = line);
    _load();
  }

  Future<void> _rename(Device d) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: d.name),
    );
    if (!mounted) return;
    if (name != null && name.trim().isNotEmpty) {
      _do(() => widget.backend.rename(d.fingerprint, name.trim()), 'Renamed');
    }
  }

  Future<void> _revoke(Device d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Revoke ${d.name}?'),
        content: const Text(
          'It will no longer be able to send to or receive from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Revoke'),
          ),
        ],
      ),
    );
    if (ok == true) _do(() => widget.backend.revoke(d.fingerprint), 'Revoked');
  }

  static String _fp(String f) => f.length >= 16 ? f.substring(0, 16) : f;

  Widget _kv(BuildContext context, String k, String v) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: Theme.of(context).textTheme.bodySmall),
        SelectableText(v, style: Theme.of(context).textTheme.bodyMedium),
      ],
    ),
  );

  Widget _details(BuildContext context, List<(String, String)> rows) => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 4),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      dense: true,
      title: const Text(
        'Details',
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      children: [for (final r in rows) _kv(context, r.$1, r.$2)],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = _status;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final thisDevice = <Widget>[
      const SectionTitle('This device'),
      if (s != null)
        Panel(
          role: PanelRole.plain,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconTile(
                    Platform.isAndroid ? BrandKind.phone : BrandKind.monitor,
                    filled: true,
                    size: 44,
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Text(s.name, style: text.titleLarge)),
                ],
              ),
              _details(context, [
                ('Fingerprint', _fp(s.fingerprint)),
                if (s.rnsAddr.isNotEmpty) ('Reticulum address', s.rnsAddr),
                if (s.rnsHubs.isNotEmpty) ('Hubs', s.rnsHubs.join('\n')),
              ]),
            ],
          ),
        ),
      if (_line.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: StatusTag(_line, active: false),
        ),
    ];
    final paired = <Widget>[
      const SectionTitle('Paired'),
      if (_devices.isEmpty)
        Panel(
          role: PanelRole.self,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TrayGlyph(
                    size: 64,
                    color: AdropTheme.tealBrand.withValues(alpha: 0.8),
                    stroke: 0.1,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No paired devices yet. Pairing lets you send files and the clipboard between this device and another one.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PairPage(backend: widget.backend),
                  ),
                ).then((_) => _load()),
                icon: const BrandIcon(BrandKind.qr),
                label: const Text('Pair a device'),
              ),
            ],
          ),
        ),
      for (final d in _devices)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.name, style: text.titleLarge),
                const SizedBox(height: 2),
                Text(d.addr, style: text.bodySmall),
                _details(context, [('Fingerprint', _fp(d.fingerprint))]),
                Wrap(
                  spacing: 4,
                  children: [
                    if (s != null && s.rnsAddr.isNotEmpty)
                      TextButton.icon(
                        onPressed: () =>
                            _do(() => widget.backend.ping(d.fingerprint), ''),
                        icon: const BrandIcon(BrandKind.nearby, size: 20),
                        label: const Text('Ping'),
                      ),
                    TextButton.icon(
                      onPressed: () => _rename(d),
                      icon: const BrandIcon(BrandKind.edit, size: 20),
                      label: const Text('Rename'),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      onPressed: () => _revoke(d),
                      icon: const BrandIcon(BrandKind.revoke, size: 20),
                      label: const Text('Revoke'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
    return Scaffold(
      appBar: const AdropBar(title: 'Devices'),
      body: PageBody(main: thisDevice, side: paired),
    );
  }
}

/// The new name for a device; owns its text controller, so it is disposed
/// once the dialog has finished closing.
class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});

  final String name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _c = TextEditingController(text: widget.name);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename'),
    content: TextField(
      controller: _c,
      autofocus: true,
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text),
        child: const Text('Rename'),
      ),
    ],
  );
}
