import 'dart:async';

import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/channel_backend.dart';
import 'package:adrop_app/backend/models.dart';
import 'package:adrop_app/ui/devices.dart';
import 'package:adrop_app/ui/pair.dart';
import 'package:adrop_app/ui/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Backend calls the test answers late, after the page may be gone.
class SlowFake implements Backend {
  final pair = Completer<String>();
  final devicesDone = Completer<List<Device>>();

  @override
  PairSession showPairing() => _Session();
  @override
  Future<String> pairUri(String uri) => pair.future;
  @override
  Future<List<Device>> devices() => devicesDone.future;
  @override
  Future<Status> status() async => Status.fromJson({});
  @override
  Future<UpdateInfo> updateCheck() => Completer<UpdateInfo>().future;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class RenameFake implements Backend {
  final renamed = <(String, String)>[];

  @override
  Future<List<Device>> devices() async => [Device('pc', 'f' * 64, '')];
  @override
  Future<Status> status() async => Status.fromJson({});
  @override
  Future<void> rename(String target, String name) async =>
      renamed.add((target, name));

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Session implements PairSession {
  final _c = StreamController<String>();
  @override
  Stream<String> get lines => _c.stream;
  @override
  void close() => _c.close();
}

void main() {
  /// Lets route transitions finish; pumpAndSettle would wait for good on the
  /// Pair page's endless "Waiting" spinner.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Opens [page] over a home screen; returns the navigator to leave it.
  Future<NavigatorState> open(WidgetTester t, Widget page) async {
    await t.pumpWidget(const MaterialApp(home: Text('home')));
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => page));
    await settle(t);
    return nav;
  }

  testWidgets('Pair: an answer after leaving the page is dropped', (t) async {
    final b = SlowFake();
    final nav = await open(t, PairPage(backend: b));
    await t.enterText(find.byType(TextField), 'adrop://pair?d=x');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pump();
    nav.pop();
    await settle(t);

    b.pair.complete('paired with pc');
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('Devices: a list after leaving the page is dropped', (t) async {
    final b = SlowFake();
    final nav = await open(t, DevicesPage(backend: b));
    nav.pop();
    await settle(t);

    b.devicesDone.complete([]);
    await t.pump();
    expect(t.takeException(), isNull);
  });

  testWidgets('Devices: rename sends the new name', (t) async {
    final b = RenameFake();
    await open(t, DevicesPage(backend: b));
    await t.tap(find.text('Rename'));
    await settle(t);
    await t.enterText(find.byType(TextField), 'laptop');
    await t.tap(find.widgetWithText(FilledButton, 'Rename'));
    await settle(t);
    expect(t.takeException(), isNull);
    expect(b.renamed, [('f' * 64, 'laptop')]);
    expect(find.byType(AlertDialog), findsNothing);
  });

  group('Settings on the phone', () {
    const core = MethodChannel('adrop/core');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => m.setMockMethodCallHandler(core, null));

    testWidgets('a refused setting is shown and the switch stays', (t) async {
      m.setMockMethodCallHandler(core, (call) async {
        if (call.method == 'getSetting') return false;
        if (call.method == 'setSetting') {
          throw PlatformException(code: 'core', message: 'core did not start');
        }
        return null;
      });
      await open(t, SettingsPage(backend: ChannelBackend()));
      await t.tap(find.text('Pair by code'));
      await settle(t);

      expect(t.takeException(), isNull);
      expect(find.text('core did not start'), findsOneWidget);
      final s = t.widget<SwitchListTile>(
        find.widgetWithText(SwitchListTile, 'Pair by code'),
      );
      expect(s.value, isFalse);
    });
  });
}
