import 'dart:io';

import 'backend.dart';

/// Runs a program to its end (Process.run).
typedef RunProcess = Future<ProcessResult> Function(
  String exe,
  List<String> args,
);

/// Starts a program that outlives this one (Process.start, detached).
typedef StartDetached = Future<void> Function(String exe, List<String> args);

/// Installs a downloaded Arch package (packaging/arch) from the window, the
/// way `adrop update install` does (cmd/adrop/update_other.go): `pacman -U`
/// as root through pkexec — the desktop's polkit agent asks for the
/// password —, then the user's daemon restarts as the new version, then the
/// window starts the new adrop-gui and exits. The programs are injected for
/// tests.
class ArchInstaller {
  ArchInstaller({
    this.run = _run,
    this.start = _start,
    this.quit = _quit,
    this.remove = _remove,
  });

  final RunProcess run;
  final StartDetached start;

  /// Ends this window once the new one is started.
  final void Function() quit;

  /// Removes the installed package from the update cache.
  final void Function(String path) remove;

  /// Runs as root with the package path as `$1` and its SHA-256 from
  /// latest.json as `$2`, neither parsed by the shell. Any of the user's
  /// processes can replace the package in the cache while the password is
  /// asked for: root copies it into a directory of its own, checks the copy
  /// and installs the copy. Exit 65: the copy is not the verified package.
  /// The same text as archScript in cmd/adrop/update_other.go (a Go test
  /// compares them).
  static const script = r'''set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
f="$d/${1##*/}"
cp -- "$1" "$f"
sum=$(sha256sum -- "$f")
if [ "${sum%% *}" != "$2" ]; then
	echo "adrop-update: $1 is not the package that was verified" >&2
	exit 65
fi
pacman -U --noconfirm -- "$f"''';

  static final _hexSHA256 = RegExp(r'^[0-9a-f]{64}$');

  /// The window of the package (/usr/bin/adrop-gui → /usr/lib/adrop).
  static const gui = '/usr/bin/adrop-gui';

  static Future<ProcessResult> _run(String exe, List<String> args) =>
      Process.run(exe, args);

  static Future<void> _start(String exe, List<String> args) async {
    await Process.start(exe, args, mode: ProcessStartMode.detached);
  }

  static void _quit() => exit(0);

  static void _remove(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException {
      // A package left in the cache is overwritten by the next download.
    }
  }

  /// Installs the package at [path] whose SHA-256 is [sha256].
  Future<void> install(String path, String sha256) async {
    if (!_hexSHA256.hasMatch(sha256)) {
      throw BackendException('The daemon gave no SHA-256 for $path.');
    }
    final ProcessResult r;
    try {
      r = await run('pkexec', [
        '/bin/sh',
        '-c',
        script,
        'adrop-update',
        path,
        sha256,
      ]);
    } on ProcessException catch (e) {
      throw BackendException(
        'Cannot run pkexec to install the package: ${e.message}',
      );
    }
    final last = lastLine(r);
    switch (r.exitCode) {
      case 0:
        break;
      // pkexec: 126 — the password dialog was dismissed, 127 — not
      // authorized (or no polkit agent); anything else is pacman's exit.
      case 65:
        throw BackendException('Not installed: $last');
      case 126:
        throw BackendException(
          'The install was cancelled.',
          code: 'update-cancelled',
        );
      case 127:
        throw BackendException(
          'Not authorized to install the update (pkexec): '
          '${last.isEmpty ? 'no polkit authentication agent?' : last}',
        );
      default:
        throw BackendException(
          'pacman -U failed (exit ${r.exitCode}): '
          '${last.isEmpty ? 'no output' : last}',
        );
    }
    remove(path);

    // The daemon runs as this user, so it is restarted as this user, not
    // by root: try-restart leaves a stopped daemon stopped.
    final ProcessResult s;
    try {
      s = await run('systemctl', ['--user', 'try-restart', 'adrop']);
    } on ProcessException catch (e) {
      throw BackendException(
        'The update is installed, but the daemon did not restart: ${e.message}',
      );
    }
    if (s.exitCode != 0) {
      throw BackendException(
        'The update is installed, but the daemon did not restart: '
        '${lastLine(s)}',
      );
    }
    // try-restart does nothing to a unit that is not running: a daemon
    // started otherwise (adrop daemon) still runs the old version.
    final a = await run('systemctl', [
      '--user',
      'is-active',
      '--quiet',
      'adrop',
    ]);
    if (a.exitCode != 0) {
      throw BackendException(
        'The update is installed, but the adrop service of systemctl --user '
        'is not running: restart the daemon yourself '
        '(systemctl --user enable --now adrop).',
      );
    }

    try {
      await start(gui, const []);
    } on ProcessException catch (e) {
      throw BackendException(
        'The update is installed; reopen the window ($gui: ${e.message}).',
      );
    }
    quit();
  }

  /// The last non-empty line a program printed, stderr first.
  static String lastLine(ProcessResult r) {
    for (final out in [r.stderr, r.stdout]) {
      final lines = '$out'
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      if (lines.isNotEmpty) return lines.last;
    }
    return '';
  }
}
