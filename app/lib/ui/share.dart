import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../backend/backend.dart';
import '../backend/channel_backend.dart';
import '../l10n/l10n.dart';
import '../release.dart';
import 'theme.dart';
import 'update_tile.dart';

/// Sharing adrop with someone. The phone shares the APK link through the
/// system's sheet, copies it, shows the release page as a QR code, or sends
/// the installed APK file itself. The PC copies the release page, shows it
/// as a QR code, or opens it in the browser.
class SharePage extends StatefulWidget {
  const SharePage({
    super.key,
    required this.backend,
    this.openPage = openReleasePage,
  });

  final Backend backend;

  /// Opens the release page; false when it could not (tests replace it).
  final Future<bool> Function(String url) openPage;

  @override
  State<SharePage> createState() => _SharePageState();
}

class _SharePageState extends State<SharePage> {
  String _version = '';
  bool _copied = false;
  bool _busy = false; // the APK is being copied for the share sheet
  String? _linkError; // under "Share link"
  String? _apkError; // under "Send the app file"
  String? _openError; // under "Open download page"

  /// The phone's own calls; null on the PC.
  ChannelBackend? get _phone {
    final b = widget.backend;
    return b is ChannelBackend ? b : null;
  }

  /// What "Copy link" copies: a phone link installs the app on another
  /// phone, the PC's page has every build.
  String get _link => _phone == null ? releasePage : apkLink;

  @override
  void initState() {
    super.initState();
    widget.backend
        .version()
        .then((v) {
          if (mounted) setState(() => _version = v);
        })
        // No version (the daemon is down): the header goes without it.
        .catchError((_) {});
  }

  static String _why(AppLocalizations l, Object e) {
    if (e is! BackendException) return l.sharingFailed('$e');
    return switch (e.code) {
      'share-none' => l.shareNoApp,
      'share-copy' => l.shareCopyFailed(e.message),
      _ => l.sharingFailed(e.message),
    };
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _link));
    if (mounted) setState(() => _copied = true);
  }

  Future<void> _shareLink(ChannelBackend phone) async {
    final l = context.l10n;
    setState(() => _linkError = null);
    try {
      await phone.shareLink('${l.shareText}\n$apkLink');
    } catch (e) {
      if (mounted) setState(() => _linkError = _why(l, e));
    }
  }

  Future<void> _shareApk(ChannelBackend phone) async {
    final l = context.l10n;
    // A previous failure is not kept on screen under a new attempt.
    setState(() {
      _busy = true;
      _apkError = null;
    });
    try {
      await phone.shareApk();
    } catch (e) {
      if (mounted) setState(() => _apkError = _why(l, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open() async {
    final l = context.l10n;
    setState(() => _openError = null);
    final ok = await widget.openPage(releasePage);
    if (mounted && !ok) {
      setState(() => _openError = l.cannotOpenBrowser);
    }
  }

  /// One way to share, keyed share-[id]; a failure shows in the error
  /// colour instead of the [subtitle], keyed share-[id]-error.
  Widget _row({
    required String id,
    required Widget icon,
    required String title,
    String? subtitle,
    String? error,
    Widget? extra,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final s = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
        child: ListTile(
          key: Key('share-$id'),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          leading: icon,
          title: Text(title),
          subtitle: subtitle == null && error == null && extra == null
              ? null
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (error != null)
                      Text(
                        error,
                        key: Key('share-$id-error'),
                        style: TextStyle(color: s.error),
                      )
                    else if (subtitle != null)
                      Text(subtitle),
                    ?extra,
                  ],
                ),
          trailing: trailing,
          enabled: onTap != null,
          onTap: onTap,
        ),
      ),
    );
  }

  Widget _header() {
    final s = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdropMark(color: s.onSurface),
          if (_version.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              context.l10n.version(_version),
              key: const Key('share-version'),
              style: TextStyle(color: s.onSurfaceVariant),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            context.l10n.aboutText,
            style: TextStyle(color: s.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final phone = _phone;
    final copy = _row(
      id: 'copy',
      icon: const BrandIcon(BrandKind.copy),
      title: l.copyLink,
      subtitle: _copied
          ? l.copied
          : (phone == null ? l.theDownloadPage : l.theAndroidApp),
      onTap: _copy,
    );
    final qr = _row(
      id: 'qr',
      icon: const BrandIcon(BrandKind.qr),
      title: l.qrCode,
      subtitle: l.scanToOpenDownloadPage,
      onTap: () => showReleaseQr(context),
    );
    return Scaffold(
      appBar: AdropBar(title: l.shareAdrop),
      body: PageBody(
        main: [
          _header(),
          if (phone != null) ...[
            _row(
              id: 'link',
              icon: const BrandIcon(BrandKind.share),
              title: l.shareLink,
              subtitle: l.shareLinkSub,
              error: _linkError,
              onTap: () => _shareLink(phone),
            ),
            copy,
            qr,
            _row(
              id: 'apk',
              icon: const BrandIcon(BrandKind.phone),
              title: l.sendAppFile,
              subtitle: l.sendAppFileSub,
              error: _apkError,
              trailing: _busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : null,
              onTap: _busy ? null : () => _shareApk(phone),
            ),
          ] else ...[
            copy,
            qr,
            _row(
              id: 'open',
              icon: const Icon(Icons.open_in_new),
              title: l.openDownloadPage,
              subtitle: l.inTheBrowser,
              error: _openError,
              extra: _openError == null
                  ? null
                  : const SelectableText(
                      releasePage,
                      key: Key('share-open-url'),
                    ),
              onTap: _open,
            ),
          ],
        ],
      ),
    );
  }
}

/// The release page as a QR code: a phone that scans it gets the page with
/// the APK, the Windows installer and the Linux build.
Future<void> showReleaseQr(BuildContext context) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    key: const Key('share-qr-dialog'),
    title: Text(context.l10n.downloadAdrop),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Dark on white whatever the theme: scanners read it best so. A
        // fixed box: the dialog asks for intrinsic sizes, which
        // QrImageView's LayoutBuilder cannot give.
        Container(
          color: Colors.white,
          padding: const EdgeInsets.all(12),
          child: SizedBox.square(
            dimension: 220,
            child: QrImageView(
              data: releasePage,
              size: 220,
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 12),
        const SelectableText(
          releasePage,
          key: Key('share-qr-link'),
          textAlign: TextAlign.center,
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.close),
      ),
    ],
  ),
);
