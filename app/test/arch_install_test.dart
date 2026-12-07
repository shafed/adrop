import 'dart:io';

import 'package:adrop_app/backend/arch_install.dart';
import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/ipc_backend.dart';
import 'package:flutter_test/flutter_test.dart';

import 'update_backend_test.dart' show FakeDaemon;

const pkg = '/home/u/.cache/adrop/update/adrop-arch-x86_64.pkg.tar.zst';
const sum = 'abababababababababababababababababababababababababababababababab';

/// Records every program the installer runs or starts, and whether it quit;
/// [results] answers the runs in order.
class Fake {
  Fake(this.results);

  final List<ProcessResult> results;
  final runs = <List<String>>[];
  final started = <List<String>>[];
  final removed = <String>[];
  var quit = false;

  Future<ProcessResult> run(String exe, List<String> args) async {
    runs.add([exe, ...args]);
    if (results.isEmpty) return ProcessResult(0, 0, '', '');
    return results.removeAt(0);
  }

  ArchInstaller installer() => ArchInstaller(
    run: run,
    start: (exe, args) async => started.add([exe, ...args]),
    quit: () => quit = true,
    remove: removed.add,
  );
}

ProcessResult result(int code, {String out = '', String err = ''}) =>
    ProcessResult(0, code, out, err);

void main() {
  group('ArchInstaller', () {
    test('pacman through pkexec, the daemon, the new window, exit', () async {
      final f = Fake([
        result(0, out: '(1/1) upgrading adrop\n'),
        result(0),
        result(0),
      ]);
      await f.installer().install(pkg, sum);
      expect(f.runs, [
        [
          'pkexec',
          '/bin/sh',
          '-c',
          ArchInstaller.script,
          'adrop-update',
          pkg,
          sum,
        ],
        ['systemctl', '--user', 'try-restart', 'adrop'],
        ['systemctl', '--user', 'is-active', '--quiet', 'adrop'],
      ]);
      expect(f.removed, [pkg]);
      expect(f.started, [
        ['/usr/bin/adrop-gui'],
      ]);
      expect(f.quit, isTrue);
    });

    for (final (name, res, want, code) in [
      (
        'replaced in the cache',
        result(
          65,
          err: 'adrop-update: /x is not the package that was verified\n',
        ),
        'Not installed: adrop-update: /x is not the package that was verified',
        '',
      ),
      (
        'dismissed',
        result(126),
        'The install was cancelled.',
        'update-cancelled',
      ),
      (
        'not authorized',
        result(
          127,
          err: 'Error executing command as another user: Not authorized\n',
        ),
        'Not authorized to install the update (pkexec): '
            'Error executing command as another user: Not authorized',
        '',
      ),
      (
        'no agent',
        result(127),
        'Not authorized to install the update (pkexec): '
            'no polkit authentication agent?',
        '',
      ),
      (
        'pacman fails',
        result(
          1,
          out: 'loading packages...\n',
          err: 'error: failed to init transaction (unable to lock database)\n',
        ),
        'pacman -U failed (exit 1): '
            'error: failed to init transaction (unable to lock database)',
        '',
      ),
    ]) {
      test('pkexec $name: a clear error, nothing else runs', () async {
        final f = Fake([res]);
        await expectLater(
          f.installer().install(pkg, sum),
          throwsA(
            isA<BackendException>()
                .having((e) => e.message, 'message', want)
                .having((e) => e.code, 'code', code),
          ),
        );
        expect(f.runs, hasLength(1));
        expect(f.removed, isEmpty);
        expect(f.started, isEmpty);
        expect(f.quit, isFalse);
      });
    }

    test('no pkexec', () async {
      final f = Fake([]);
      final i = ArchInstaller(
        run: (exe, args) async =>
            throw ProcessException(exe, args, 'No such file'),
        start: (exe, args) async => f.started.add([exe]),
        quit: () => f.quit = true,
        remove: f.removed.add,
      );
      await expectLater(
        i.install(pkg, sum),
        throwsA(
          isA<BackendException>().having(
            (e) => e.message,
            'message',
            contains('Cannot run pkexec'),
          ),
        ),
      );
      expect(f.started, isEmpty);
      expect(f.quit, isFalse);
    });

    test('installed, but the daemon was not running', () async {
      final f = Fake([result(0), result(0), result(3)]);
      await expectLater(
        f.installer().install(pkg, sum),
        throwsA(
          isA<BackendException>().having(
            (e) => e.message,
            'message',
            contains('is not running'),
          ),
        ),
      );
      expect(f.started, isEmpty);
      expect(f.quit, isFalse);
    });

    test('no SHA-256: nothing runs as root', () async {
      final f = Fake([]);
      await expectLater(
        f.installer().install(pkg, ''),
        throwsA(isA<BackendException>()),
      );
      expect(f.runs, isEmpty);
    });

    test('installed, but the daemon did not restart', () async {
      final f = Fake([
        result(0),
        result(1, err: 'Failed to connect to bus: No medium found\n'),
      ]);
      await expectLater(
        f.installer().install(pkg, sum),
        throwsA(
          isA<BackendException>().having(
            (e) => e.message,
            'message',
            'The update is installed, but the daemon did not restart: '
                'Failed to connect to bus: No medium found',
          ),
        ),
      );
      expect(f.removed, [pkg]);
      expect(f.started, isEmpty);
      expect(f.quit, isFalse);
    });
  });

  group('IpcBackend on Linux', () {
    late FakeDaemon daemon;
    tearDown(() => daemon.stop());

    Future<FakeDaemon> download(String path) => FakeDaemon.start(
      (req) => [
        {'line': 'downloading the update'},
        {
          'update': {
            'current': '0.1.0',
            'latest': '0.2.0',
            'newer': true,
            'installable': true,
            'path': path,
            'sha256': sum,
          },
          'line': path,
          'done': true,
        },
      ],
    );

    test('updateInstall installs the package from the cache', () async {
      daemon = await download(pkg);
      final f = Fake([result(0), result(0), result(0)]);
      await IpcBackend(
        socket: daemon.socket,
        launchInstaller: f.installer().install,
        updateDir: '/home/u/.cache/adrop/update',
        windows: false,
      ).updateInstall();
      expect(daemon.requests.single, {'cmd': 'update-download'});
      expect(f.runs.first.sublist(5), [pkg, sum]);
      expect(f.quit, isTrue);
    });

    // These tests run in flutter_tester, not /usr/lib/adrop/adrop-gui: the
    // default installer refuses before anything runs as root.
    test('a window not from the package installs nothing', () async {
      daemon = await download(pkg);
      await expectLater(
        IpcBackend(
          socket: daemon.socket,
          updateDir: '/home/u/.cache/adrop/update',
          windows: false,
        ).updateInstall(),
        throwsA(
          isA<BackendException>().having(
            (e) => e.message,
            'message',
            contains('not the one of the Arch package'),
          ),
        ),
      );
    });

    test('updateInstall installs nothing outside the cache', () async {
      daemon = await download('/tmp/adrop-arch-x86_64.pkg.tar.zst');
      final f = Fake([]);
      await expectLater(
        IpcBackend(
          socket: daemon.socket,
          launchInstaller: f.installer().install,
          updateDir: '/home/u/.cache/adrop/update',
          windows: false,
        ).updateInstall(),
        throwsA(isA<BackendException>()),
      );
      expect(f.runs, isEmpty);
    });
  });

  // Go's os.UserCacheDir()/adrop/update, where the daemon downloads.
  test('the default Linux update folder is the daemon\'s cache', () {
    final dir = IpcBackend(windows: false).updateDir;
    final xdg = Platform.environment['XDG_CACHE_HOME'] ?? '';
    final cache = xdg.startsWith('/')
        ? xdg
        : '${Platform.environment['HOME']}/.cache';
    expect(dir, '$cache/adrop/update');
  });
}
