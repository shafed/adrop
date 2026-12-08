import 'package:flutter/material.dart';

import '../backend/backend.dart';
import '../backend/channel_backend.dart';
import '../l10n/l10n.dart';
import '../l10n/language.dart';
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
  /// The phone's switches, by their key in SharedPreferences.
  static const _keys = ['background', 'tapPair', 'reticulum'];

  /// A switch's title and the line under it.
  static (String, String) _text(AppLocalizations l, String key) =>
      switch (key) {
        'background' => (l.settingBackground, l.settingBackgroundSub),
        'tapPair' => (l.settingTapPair, l.settingTapPairSub),
        _ => (l.settingReticulum, l.settingReticulumSub),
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
    for (final k in _keys) {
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
    appBar: AdropBar(title: context.l10n.settings),
    body: PageBody(
      main: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
            child: UpdateTile(backend: widget.backend),
          ),
        ),
        ValueListenableBuilder(
          valueListenable: language,
          builder: (context, code, _) => code == null
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Panel(
                    padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                    child: _languageTile(context, code),
                  ),
                ),
        ),
        if (_phone case final phone?) ...[
          for (final k in _keys)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Panel(
                padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
                child: SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                  title: Text(_text(context.l10n, k).$1),
                  subtitle: Text(_text(context.l10n, k).$2),
                  value: _values[k] ?? false,
                  // One change at a time: each may restart the service.
                  onChanged: _saving ? null : (v) => _set(phone, k, v),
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
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(context.l10n.settingsRestartNote),
          ),
        ],
      ],
    ),
  );

  /// The app's language: the system's, or English or Russian by their own
  /// names.
  Widget _languageTile(BuildContext context, String code) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
    title: Text(context.l10n.language),
    trailing: DropdownButton<String>(
      key: const Key('language'),
      value: code,
      underline: const SizedBox.shrink(),
      onChanged: (c) {
        if (c != null && c != code) language.choose(c);
      },
      items: [
        DropdownMenuItem(value: '', child: Text(context.l10n.languageSystem)),
        const DropdownMenuItem(value: 'en', child: Text('English')),
        const DropdownMenuItem(value: 'ru', child: Text('Русский')),
      ],
    ),
  );
}
