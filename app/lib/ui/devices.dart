import 'dart:io';

import 'package:flutter/material.dart';

import '../backend/backend.dart';
import '../backend/models.dart';
import '../l10n/l10n.dart';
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
    final l = context.l10n;
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: d.name),
    );
    if (!mounted) return;
    if (name != null && name.trim().isNotEmpty) {
      _do(() => widget.backend.rename(d.fingerprint, name.trim()), l.renamed);
    }
  }

  Future<void> _revoke(Device d) async {
    final l = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(l.revokeQuestion(d.name)),
        content: Text(l.revokeExplain),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.revoke),
          ),
        ],
      ),
    );
    if (ok == true) _do(() => widget.backend.revoke(d.fingerprint), l.revoked);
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
      title: Text(
        context.l10n.details,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
      ),
      children: [for (final r in rows) _kv(context, r.$1, r.$2)],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = _status;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final thisDevice = <Widget>[
      SectionTitle(l.thisDevice),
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
                (l.fingerprint, _fp(s.fingerprint)),
                if (s.rnsAddr.isNotEmpty) (l.reticulumAddress, s.rnsAddr),
                if (s.rnsHubs.isNotEmpty) (l.hubs, s.rnsHubs.join('\n')),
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
      SectionTitle(l.paired),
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
                      l.noPairedDevicesExplain,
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
                label: Text(l.pairADevice),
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
                _details(context, [(l.fingerprint, _fp(d.fingerprint))]),
                Wrap(
                  spacing: 4,
                  children: [
                    if (s != null && s.rnsAddr.isNotEmpty)
                      TextButton.icon(
                        onPressed: () =>
                            _do(() => widget.backend.ping(d.fingerprint), ''),
                        icon: const BrandIcon(BrandKind.nearby, size: 20),
                        label: Text(l.ping),
                      ),
                    TextButton.icon(
                      onPressed: () => _rename(d),
                      icon: const BrandIcon(BrandKind.edit, size: 20),
                      label: Text(l.rename),
                    ),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.error,
                      ),
                      onPressed: () => _revoke(d),
                      icon: const BrandIcon(BrandKind.revoke, size: 20),
                      label: Text(l.revoke),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
    ];
    return Scaffold(
      appBar: AdropBar(title: l.devices),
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
    title: Text(context.l10n.rename),
    content: TextField(
      controller: _c,
      autofocus: true,
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _c.text),
        child: Text(context.l10n.rename),
      ),
    ],
  );
}
