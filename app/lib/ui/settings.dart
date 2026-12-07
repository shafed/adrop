import 'package:flutter/material.dart';

import '../backend/backend.dart';
import '../backend/channel_backend.dart';
import 'theme.dart';
import 'update_tile.dart';

/// Settings: the update row on top (both platforms), then the phone's
/// switches. The features of PLAN.md steps 2–4 start switched off until they
/// have run on real devices.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.backend});

  final Backend backend;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  static const _keys = {
    'background': (
      'Receive when the app is closed',
      'Keeps a foreground service running, also after a reboot.',
    ),
    'tapPair': (
      'Pair by code',
      'Devices on the same Wi-Fi can pair by tapping and comparing a 6-digit code.',
    ),
    'reticulum': (
      'Outside this network',
      'Reach paired devices in other networks through public Reticulum hubs.',
    ),
  };
  final Map<String, bool> _values = {};

  /// The phone's own settings (Kotlin SharedPreferences); none on the PC.
  ChannelBackend? get _phone {
    final b = widget.backend;
    return b is ChannelBackend ? b : null;
  }

  @override
  void initState() {
    super.initState();
    final phone = _phone;
    if (phone == null) return;
    for (final k in _keys.keys) {
      phone.setting(k).then((v) {
        if (mounted) setState(() => _values[k] = v);
      });
    }
  }

  bool _saving = false;
  String? _error;

  /// Saves a switch; a refused change leaves it as it was and says why.
  Future<void> _set(ChannelBackend phone, String key, bool v) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    String? err;
    try {
      await phone.setSetting(key, v);
    } catch (e) {
      err = '$e';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = err;
      if (err == null) _values[key] = v;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: const AdropBar(title: 'Settings'),
    body: PageBody(
      main: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
            child: UpdateTile(backend: widget.backend),
          ),
        ),
        if (_phone case final phone?) ...[
          for (final e in _keys.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  title: Text(e.value.$1),
                  subtitle: Text(e.value.$2),
                  value: _values[e.key] ?? false,
                  // One change at a time: each may restart the service.
                  onChanged: _saving ? null : (v) => _set(phone, e.key, v),
                ),
              ),
            ),
          if (_error case final err?)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                err,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'Changes to pairing and Reticulum restart the service.',
            ),
          ),
        ],
      ],
    ),
  );
}
