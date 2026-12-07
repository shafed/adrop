import 'dart:convert';
import 'dart:io';

import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/ipc_backend.dart';
import 'package:adrop_app/backend/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// A daemon stand-in on a Unix socket: answers each request with [answer]'s
/// responses (internal/ipc: newline-delimited JSON, the last one "done").
class FakeDaemon {
  FakeDaemon._(this.dir, this._server, this.answer) {
    _server.listen((s) async {
      final line = await s
          .cast<List<int>>()
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .first;
      final req = jsonDecode(line) as Map<String, dynamic>;
      requests.add(req);
      for (final r in answer(req)) {
        s.write('${jsonEncode(r)}\n');
      }
      await s.flush();
      await s.close();
    });
  }

  static Future<FakeDaemon> start(
    List<Map<String, dynamic>> Function(Map<String, dynamic>) answer,
  ) async {
    final dir = await Directory.systemTemp.createTemp('adrop-ipc');
    final server = await ServerSocket.bind(
      InternetAddress('${dir.path}/adrop.sock', type: InternetAddressType.unix),
      0,
    );
    return FakeDaemon._(dir, server, answer);
  }

  final Directory dir;
  final ServerSocket _server;
  final List<Map<String, dynamic>> Function(Map<String, dynamic>) answer;
  final requests = <Map<String, dynamic>>[];

  String get socket => '${dir.path}/adrop.sock';

  Future<void> stop() async {
    await _server.close();
    await dir.delete(recursive: true);
  }
}

void main() {
  group('UpdateInfo.fromJson', () {
    test('reads every field', () {
      final u = UpdateInfo.fromJson({
        'current': '0.1.0',
        'latest': '0.2.0',
        'newer': true,
        'installable': true,
        'page': 'https://example.invalid/releases/latest',
      });
      expect(u.current, '0.1.0');
      expect(u.latest, '0.2.0');
      expect(u.newer, isTrue);
      expect(u.installable, isTrue);
      expect(u.page, 'https://example.invalid/releases/latest');
    });

    test('missing fields are empty and false', () {
      final u = UpdateInfo.fromJson({});
      expect(u.current, '');
      expect(u.latest, '');
      expect(u.newer, isFalse);
      expect(u.installable, isFalse);
      expect(u.page, '');
    });

    test('only a true newer counts', () {
      final u = UpdateInfo.fromJson({'newer': 'yes', 'installable': 1});
      expect(u.newer, isFalse);
      expect(u.installable, isFalse);
    });
  });

  group('IpcBackend version', () {
    late FakeDaemon daemon;
    tearDown(() => daemon.stop());

    test('reads the version from the daemon status', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {
            'status': {'name': 'pc', 'version': '0.3.1'},
            'done': true,
          },
        ],
      );
      expect(await IpcBackend(socket: daemon.socket).version(), '0.3.1');
      expect(daemon.requests.single, {'cmd': 'status'});
    });

    test('an older daemon without one gives an empty version', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {
            'status': {'name': 'pc'},
            'done': true,
          },
        ],
      );
      expect(await IpcBackend(socket: daemon.socket).version(), '');
    });
  });

  group('IpcBackend updates', () {
    late FakeDaemon daemon;
    tearDown(() => daemon.stop());

    test('updateCheck sends update-check and reads the update', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {
            'update': {
              'current': '0.1.0',
              'latest': '0.2.0',
              'newer': true,
              'installable': false,
              'page': 'https://example.invalid/latest',
            },
            'done': true,
          },
        ],
      );
      final u = await IpcBackend(socket: daemon.socket).updateCheck();
      expect(daemon.requests.single, {'cmd': 'update-check'});
      expect(u.latest, '0.2.0');
      expect(u.newer, isTrue);
      expect(u.installable, isFalse);
      expect(u.page, 'https://example.invalid/latest');
    });

    test('updateCheck passes the daemon error on', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {'err': 'update: HTTP 404', 'done': true},
        ],
      );
      await expectLater(
        IpcBackend(socket: daemon.socket).updateCheck(),
        throwsA(
          isA<BackendException>().having(
            (e) => e.message,
            'message',
            'update: HTTP 404',
          ),
        ),
      );
    });

    test('updateInstall downloads, then launches the installer', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {'line': 'downloading the update'},
          {
            'update': {
              'current': '0.1.0',
              'latest': '0.2.0',
              'newer': true,
              'installable': true,
              'path': r'C:\cache\adrop-windows-setup.exe',
            },
            'line': r'C:\cache\adrop-windows-setup.exe',
            'done': true,
          },
        ],
      );
      final launched = <String>[];
      await IpcBackend(
        socket: daemon.socket,
        launchInstaller: (p, _) async => launched.add(p),
        updateDir: r'C:\cache',
        windows: true,
      ).updateInstall();
      expect(daemon.requests.single, {'cmd': 'update-download'});
      expect(launched, [r'C:\cache\adrop-windows-setup.exe']);
    });

    test('updateInstall launches nothing outside the update folder', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {
            'update': {'path': r'C:\Users\x\evil.exe'},
            'done': true,
          },
        ],
      );
      final launched = <String>[];
      await expectLater(
        IpcBackend(
          socket: daemon.socket,
          launchInstaller: (p, _) async => launched.add(p),
          updateDir: r'C:\cache',
          windows: true,
        ).updateInstall(),
        throwsA(isA<BackendException>()),
      );
      expect(launched, isEmpty);
    });

    test('updateInstall launches nothing when the download failed', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {'err': 'update: sha256 mismatch', 'done': true},
        ],
      );
      final launched = <String>[];
      await expectLater(
        IpcBackend(
          socket: daemon.socket,
          launchInstaller: (p, _) async => launched.add(p),
          updateDir: r'C:\cache',
          windows: true,
        ).updateInstall(),
        throwsA(isA<BackendException>()),
      );
      expect(launched, isEmpty);
    });

    test('updateInstall launches nothing without a path', () async {
      daemon = await FakeDaemon.start(
        (req) => [
          {'done': true},
        ],
      );
      final launched = <String>[];
      await expectLater(
        IpcBackend(
          socket: daemon.socket,
          launchInstaller: (p, _) async => launched.add(p),
          updateDir: r'C:\cache',
          windows: true,
        ).updateInstall(),
        throwsA(isA<BackendException>()),
      );
      expect(launched, isEmpty);
    });
  });

  test('no daemon: a BackendException, not a socket error', () async {
    final dir = await Directory.systemTemp.createTemp('adrop-ipc');
    addTearDown(() => dir.delete(recursive: true));
    await expectLater(
      IpcBackend(socket: '${dir.path}/none.sock').updateCheck(),
      throwsA(isA<BackendException>()),
    );
  });
}
