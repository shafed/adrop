import 'dart:io';

import 'package:flutter/material.dart';

import '../backend/backend.dart';
import '../backend/models.dart';
import '../l10n/l10n.dart';

/// Opens [url] in the browser; false when that did not work.
Future<bool> openReleasePage(String url) async {
  try {
    final r = await Process.run(Platform.isWindows ? 'explorer' : 'xdg-open', [
      url,
    ]);
    // explorer exits with 1 even when it opened the page.
    return Platform.isWindows || r.exitCode == 0;
  } on ProcessException {
    return false;
  }
}

/// The update row: one tap compares this build with the latest release;
/// when a newer one is out the same row installs it (Windows, Android, the
/// Arch package) or opens its page (any other Linux install). Only on a tap — the
/// program never goes to the network for an update by itself.
class UpdateTile extends StatefulWidget {
  const UpdateTile({
    super.key,
    required this.backend,
    this.openPage = openReleasePage,
  });

  final Backend backend;

  /// Opens the release page; false when it could not (tests replace it).
  final Future<bool> Function(String url) openPage;

  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  UpdateInfo? _info; // the last check's answer
  bool _busy = false;
  String _status = ''; // the line under the title
  String? _url; // the page to show when it could not be opened

  UpdateInfo? get _newer => _info?.newer == true ? _info : null;

  Future<void> _run(String status, Future<void> Function() job) async {
    final l = context.l10n;
    setState(() {
      _busy = true;
      _status = status;
      _url = null;
    });
    try {
      await job();
    } on BackendException catch (e) {
      if (mounted) setState(() => _status = _why(l, e));
    } catch (e) {
      if (mounted) setState(() => _status = l.updateFailed('$e'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _why(AppLocalizations l, BackendException e) =>
      switch (e.code) {
        'install-permission' => l.allowInstallApps,
        'update-cancelled' => l.updateCancelled,
        _ => l.updateFailed(e.message),
      };

  Future<void> _check() {
    final l = context.l10n;
    return _run(l.checking, () async {
      final r = await widget.backend.updateCheck();
      if (!mounted) return;
      setState(() {
        _info = r;
        _status = !r.newer
            ? l.upToDate(r.current)
            : l.newerIsOut(r.latest, r.current);
      });
    });
  }

  Future<void> _install(UpdateInfo r) {
    final l = context.l10n;
    return _run(l.downloadingVersion(r.latest), () async {
      await widget.backend.updateInstall();
      if (mounted) setState(() => _status = l.installingVersion(r.latest));
    });
  }

  Future<void> _open(UpdateInfo r) async {
    final l = context.l10n;
    final ok = await widget.openPage(r.page);
    if (!mounted) return;
    setState(() {
      _url = ok ? null : r.page;
      _status = ok
          ? l.downloadFromOpenedPage(r.latest)
          : l.downloadFromThisPage(r.latest);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final r = _newer;
    final String title;
    VoidCallback? tap;
    if (r == null) {
      title = l.checkForUpdates;
      tap = _check;
    } else if (r.installable) {
      title = l.installVersion(r.latest);
      tap = () => _install(r);
    } else {
      title = l.openPageOfVersion(r.latest);
      tap = () => _open(r);
    }
    return ListTile(
      key: const Key('update'),
      leading: const Icon(Icons.system_update),
      title: Text(title),
      subtitle: _status.isEmpty && _url == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_status.isNotEmpty)
                  Text(_status, key: const Key('update-status')),
                if (_url != null)
                  SelectableText(_url!, key: const Key('update-url')),
              ],
            ),
      trailing: _busy
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      enabled: !_busy,
      onTap: tap,
    );
  }
}
