import 'dart:async';
import 'dart:convert';

import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/channel_backend.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _core = MethodChannel('adrop/core');
const _events = EventChannel('adrop/events');

/// Stands in for MainActivity: one event sink at a time, as its StreamHandler
/// keeps, and the core's answers to method calls.
class FakeActivity {
  FakeActivity(this.answer) {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockStreamHandler(
      _events,
      MockStreamHandler.inline(
        onListen: (_, sink) {
          listens++;
          this.sink = sink;
        },
        onCancel: (_) {
          cancels++;
          sink = null;
        },
      ),
    );
    m.setMockMethodCallHandler(_core, (call) async {
      calls.add(call.method);
      return answer(call);
    });
  }

  final Future<Object?> Function(MethodCall) answer;
  MockStreamHandlerEventSink? sink;
  int listens = 0, cancels = 0;
  final calls = <String>[];

  void push(Map<String, Object?> event) => sink?.success(jsonEncode(event));

  void stop() {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockStreamHandler(_events, null);
    m.setMockMethodCallHandler(_core, null);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ChannelBackend events', () {
    late FakeActivity a;
    tearDown(() => a.stop());

    test('a send does not silence the home page listener', () async {
      a = FakeActivity((call) async => '');
      final b = ChannelBackend();
      final home = <String>[];
      final sub = b.events().listen((e) => home.add(e.kind));
      await pumpEventQueue();
      a.push({'kind': 'recv-start'});
      await pumpEventQueue();

      await b.sendFiles('pc', ['/x'], (_) {});
      await pumpEventQueue();
      a.push({'kind': 'pair-request'});
      await pumpEventQueue();

      expect(home, ['recv-start', 'pair-request']);
      await sub.cancel();
    });

    test('send progress reaches the caller while home listens', () async {
      final answered = Completer<Object?>();
      a = FakeActivity((call) => answered.future);
      final b = ChannelBackend();
      final home = <String>[];
      final sub = b.events().listen((e) => home.add(e.kind));
      await pumpEventQueue();

      final progress = <String>[];
      final sent = b.sendFiles('pc', ['/x'], progress.add);
      await pumpEventQueue();
      a.push({'kind': 'send-progress', 'file': 'x 1/1'});
      await pumpEventQueue();
      answered.complete('');
      await sent;

      expect(progress, ['x 1/1']);
      expect(home, ['send-progress']);
      expect(a.listens, 1, reason: 'one platform listen for all listeners');
      await sub.cancel();
    });
  });

  group('ChannelBackend pairing session', () {
    late FakeActivity a;
    tearDown(() => a.stop());

    test('closing before the code arrives throws nothing', () async {
      final uri = Completer<Object?>();
      a = FakeActivity((call) async {
        if (call.method == 'showPairing') return uri.future;
        return null;
      });
      final errors = <Object>[];
      await runZonedGuarded(() async {
        final s = ChannelBackend().showPairing();
        s.lines.listen((_) {}, onError: (_) {});
        s.close();
        uri.complete('adrop://pair?d=x');
        await pumpEventQueue();
      }, (e, _) => errors.add(e));
      expect(errors, isEmpty);
    });

    test('a paired event reaches the session', () async {
      a = FakeActivity((call) async {
        if (call.method == 'showPairing') return 'adrop://pair?d=x';
        return null;
      });
      final s = ChannelBackend().showPairing();
      final lines = <String>[];
      s.lines.listen(lines.add);
      await pumpEventQueue();
      a.push({'kind': 'paired', 'peer': 'pc'});
      await pumpEventQueue();
      expect(lines, ['adrop://pair?d=x', 'paired with pc']);
      s.close();
    });

    test('leaving the page closes the pairing window', () async {
      a = FakeActivity((call) async {
        if (call.method == 'showPairing') return 'adrop://pair?d=x';
        return null;
      });
      final s = ChannelBackend().showPairing();
      s.lines.listen((_) {});
      await pumpEventQueue();
      s.close();
      await pumpEventQueue();
      expect(a.calls, ['showPairing', 'hidePairing']);
    });

    test('leaving early closes the window after it opens', () async {
      final uri = Completer<Object?>();
      a = FakeActivity((call) async {
        if (call.method == 'showPairing') return uri.future;
        return null;
      });
      final s = ChannelBackend().showPairing();
      s.lines.listen((_) {});
      await pumpEventQueue();
      s.close();
      await pumpEventQueue();
      expect(a.calls, ['showPairing'], reason: 'hide must not overtake show');
      uri.complete('adrop://pair?d=x');
      await pumpEventQueue();
      expect(a.calls, ['showPairing', 'hidePairing']);
    });
  });

  group('ChannelBackend version', () {
    late FakeActivity a;
    tearDown(() => a.stop());

    test('asks the activity for the APK version', () async {
      a = FakeActivity(
        (call) async => call.method == 'version' ? '0.3.1' : null,
      );
      expect(await ChannelBackend().version(), '0.3.1');
      expect(a.calls, ['version']);
    });

    test('a refused call becomes a BackendException with its code', () async {
      a = FakeActivity(
        (call) async => throw PlatformException(code: 'core', message: 'no'),
      );
      await expectLater(
        ChannelBackend().version(),
        throwsA(isA<BackendException>().having((e) => e.code, 'code', 'core')),
      );
    });
  });
}
