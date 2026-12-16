import 'dart:async';
import 'dart:io';

import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/models.dart';
import 'package:adrop_app/ui/home.dart';
import 'package:adrop_app/ui/share.dart';
import 'package:adrop_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A daemon stand-in for HomePage: one paired device, sends that finish when
/// the test says, events the test pushes.
class HomeFake implements Backend {
  HomeFake({this.eventsFail = false, this.holdText = false});

  final bool eventsFail;

  /// sendText waits for textDone instead of answering at once.
  final bool holdText;
  final textDone = <Completer<String>>[];
  int subscribes = 0;
  StreamController<AdropEvent>? live;
  final sends = <List<String>>[];
  final sendDone = <Completer<String>>[];
  final sendProgress = <void Function(String)>[];
  final textProgress = <void Function(String)?>[];
  final texts = <String?>[];
  final confirms = <(String, bool)>[];

  @override
  Stream<AdropEvent> events() {
    subscribes++;
    if (eventsFail) return Stream.error(Exception('The daemon stopped.'));
    live = StreamController<AdropEvent>();
    return live!.stream;
  }

  @override
  Future<List<Device>> devices() async => [Device('pc', 'f' * 64, '')];
  @override
  Future<List<NearbyDevice>> nearby() async => [];
  @override
  Future<List<QueueItem>> queue() async => [];
  @override
  Future<String> version() async => '0.3.1';

  @override
  Future<String> sendFiles(
    String target,
    List<String> paths,
    void Function(String) progress,
  ) {
    sends.add(paths);
    sendProgress.add(progress);
    final c = Completer<String>();
    sendDone.add(c);
    return c.future;
  }

  @override
  Future<String> sendText(
    String target,
    String? text, [
    void Function(String)? progress,
  ]) {
    texts.add(text);
    textProgress.add(progress);
    if (!holdText) return Future.value('clipboard sent');
    final c = Completer<String>();
    textDone.add(c);
    return c.future;
  }

  @override
  Future<void> confirmPair(String id, bool ok) async => confirms.add((id, ok));

  @override
  bool get canSendOwnClipboard => true;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class CancellableHomeFake extends HomeFake implements CancellableFiles {
  final ids = <String>[];
  final cancelled = <String>[];

  @override
  Future<String> sendCancellableFiles(
    String id,
    String target,
    List<String> paths,
    void Function(String) progress,
  ) {
    ids.add(id);
    return sendFiles(target, paths, progress);
  }

  @override
  Future<void> cancelFileSend(String id) async {
    cancelled.add(id);
    sendDone[ids.indexOf(id)].completeError(
      BackendException('file send cancelled', code: 'send-cancelled'),
    );
  }
}

AdropEvent pairRequest() => AdropEvent.fromJson({
  'kind': 'pair-request',
  'pair': {
    'id': 'p1',
    'name': 'tablet',
    'fingerprint': 'a' * 64,
    'code': '123456',
  },
});

void main() {
  late Directory tmp;
  String? clipboard;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('adrop-home');
    clipboard = null;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  String file(String name) {
    final f = File('${tmp.path}/$name')..writeAsStringSync(name);
    return f.path;
  }

  Future<void> pump(WidgetTester t, Backend b) async {
    t.view.physicalSize = const Size(1200, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': clipboard} : null,
    );
    await t.pumpWidget(MaterialApp(home: HomePage(backend: b)));
    await t.pump();
  }

  Future<void> unmount(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  Future<void> paste(WidgetTester t, String path) async {
    clipboard = path;
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyV);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
  }

  testWidgets('a batch staged during a send is sent after it', (t) async {
    final b = HomeFake();
    await pump(t, b);
    final a = file('a.txt'), c = file('b.txt');

    await paste(t, a);
    expect(b.sends, [
      [a],
    ]);
    await paste(t, c);
    b.sendDone[0].complete('');
    await t.pump();
    await t.pump();

    expect(b.sends, [
      [a],
      [c],
    ], reason: 'the second batch must not be marked sent unsent');
    b.sendDone[1].complete('');
    await t.pump();
    expect(find.text('Sent 1 item(s) to pc'), findsOneWidget);
    await unmount(t);
  });

  testWidgets(
    'cancel stops the active file transfer and keeps the file staged',
    (t) async {
      final b = CancellableHomeFake();
      await pump(t, b);
      final a = file('cancel.txt');
      await paste(t, a);
      expect(b.ids.single, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(find.text('Cancel sending'), findsNothing);
      b.sendProgress.single('preparing files');
      await t.pump();
      await t.ensureVisible(find.text('Cancel sending'));
      await t.tap(find.text('Cancel sending'));
      await t.pump();
      expect(b.cancelled, b.ids);
      expect(find.text('Sending cancelled'), findsOneWidget);
      expect(find.text('cancel.txt'), findsOneWidget);
      expect(find.text('Cancel sending'), findsNothing);
      await unmount(t);
    },
  );

  testWidgets('a failed file send keeps the typed text', (t) async {
    final b = HomeFake();
    await pump(t, b);
    final a = file('a.txt');
    await paste(t, a);
    b.sendDone[0].completeError(Exception('refused'));
    await t.pump();

    await t.enterText(find.byType(TextField), 'note');
    await t.pump();
    await t.tap(find.text('Send files and text → pc'));
    await t.pump();
    b.sendDone[1].completeError(Exception('refused again'));
    await t.pump();
    await t.pump();
    expect(b.texts, isEmpty, reason: 'the text went without the files');
    await unmount(t);
  });

  testWidgets('a text send shows it is under way and takes one tap', (t) async {
    final b = HomeFake(holdText: true);
    await pump(t, b);
    await t.enterText(find.byType(TextField), 'hello');
    await t.pump();
    await t.tap(find.text('Send text → pc'));
    await t.pump();
    expect(find.text('Sending text to pc…'), findsOneWidget);
    await t.tap(find.text('Sending text to pc…'));
    await t.pump();
    expect(b.texts, ['hello'], reason: 'a second tap sent it again');

    b.textDone[0].complete('sent over a direct channel');
    await t.pump();
    await t.pump();
    expect(find.text('Sending text to pc…'), findsNothing);
    await unmount(t);
  });

  testWidgets('the full-screen page shows the send on its button and closes '
      'when it is done', (t) async {
    final b = HomeFake(holdText: true);
    await pump(t, b);
    await t.enterText(find.byType(TextField), 'hello');
    await t.pump();
    await t.tap(find.byTooltip('Open full screen'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'hello\nworld');
    await t.pump();
    await t.tap(find.text('Send text → pc'));
    // Not pumpAndSettle: the held send's spinner never settles.
    await t.pump();
    expect(b.texts, ['hello\nworld']);
    // Still on the page, its button showing the send and the route.
    expect(find.byTooltip('Open full screen'), findsNothing);
    expect(find.text('Sending text to pc…'), findsOneWidget);
    b.textProgress[0]!('trying a direct channel');
    await t.pump();
    expect(find.text('trying a direct channel…'), findsOneWidget);
    b.textDone[0].complete('sent over a direct channel');
    await t.pump();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Open full screen'), findsOneWidget);
    expect(find.text('Sending text to pc…'), findsNothing);
    await unmount(t);
  });

  testWidgets('a failed send from the full-screen page keeps it open with '
      'the text', (t) async {
    final b = HomeFake(holdText: true);
    await pump(t, b);
    await t.tap(find.byTooltip('Open full screen'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'keep me');
    await t.pump();
    await t.tap(find.text('Send text → pc'));
    await t.pump();
    b.textDone[0].completeError('no route');
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Open full screen'), findsNothing);
    expect(find.text('keep me'), findsOneWidget);
    await unmount(t);
  });

  testWidgets('a text send shows the route it is trying', (t) async {
    final b = HomeFake(holdText: true);
    await pump(t, b);
    await t.enterText(find.byType(TextField), 'hello');
    await t.pump();
    await t.tap(find.text('Send text → pc'));
    await t.pump();
    b.textProgress[0]!('trying a direct channel');
    await t.pump();
    expect(find.text('Sending text to pc…'), findsOneWidget);
    expect(find.text('trying a direct channel…'), findsOneWidget);
    b.textProgress[0]!('sending through reticulum hubs');
    await t.pump();
    expect(find.text('sending through reticulum hubs…'), findsOneWidget);
    b.textDone[0].complete('clipboard sent through reticulum hubs');
    await t.pump();
    await t.pump();
    await unmount(t);
  });

  testWidgets('a file send shows its percentage on the button', (t) async {
    final b = HomeFake();
    await pump(t, b);
    await paste(t, file('a.txt'));
    b.sendProgress[0]('trying a direct channel');
    await t.pump();
    expect(find.text('Sending 1 item(s) to pc…'), findsOneWidget);
    expect(find.text('trying a direct channel…'), findsOneWidget);
    b.sendProgress[0]('a.txt: 45%');
    await t.pump();
    expect(find.text('a.txt · 45%'), findsOneWidget);
    final bar = t.widget<LinearProgressIndicator>(
      find.byKey(const Key('send-progress')),
    );
    expect(bar.value, closeTo(0.45, 1e-9));
    b.sendDone[0].complete('');
    await t.pump();
    await t.pump();
    expect(find.byKey(const Key('send-progress')), findsNothing);
    await unmount(t);
  });

  testWidgets('a file send shows its progress once, on the button', (t) async {
    final b = HomeFake();
    await pump(t, b);
    await paste(t, file('a.txt'));
    expect(find.textContaining('Connecting'), findsNothing);
    b.sendProgress[0]('trying a direct channel');
    await t.pump();
    expect(find.textContaining('trying a direct channel'), findsOneWidget);
    b.sendProgress[0]('a.txt: 45%');
    await t.pump();
    expect(find.textContaining('45%'), findsOneWidget);
    b.sendDone[0].complete('');
    await t.pump();
    await t.pump();
    expect(find.text('Sent 1 item(s) to pc'), findsOneWidget);
    expect(find.textContaining('45%'), findsNothing);
    await unmount(t);
  });

  testWidgets('a queued file send says so under the files', (t) async {
    final b = HomeFake();
    await pump(t, b);
    await paste(t, file('a.txt'));
    b.sendProgress[0]('a.txt: 10%');
    await t.pump();
    b.sendDone[0].complete('pc is offline; will retry');
    await t.pump();
    await t.pump();
    expect(find.text('Queued: pc is offline; will retry'), findsOneWidget);
    expect(find.textContaining('10%'), findsNothing);
    await unmount(t);
  });

  testWidgets('several files show which one and the whole send', (t) async {
    final b = HomeFake();
    await pump(t, b);
    await paste(t, file('a.txt'));
    b.sendProgress[0]('sending b.txt (2/3)…');
    await t.pump();
    expect(
      t.widget<Text>(find.byKey(const Key('send-detail'))).data,
      'sending b.txt (2/3)…',
      reason: 'a line that ends in an ellipsis gets no second one',
    );
    b.sendProgress[0]('b.txt: 45% · 2/3 · 30%');
    await t.pump();
    expect(
      t.widget<Text>(find.byKey(const Key('send-detail'))).data,
      '2/3 · b.txt · 30%',
    );
    final bar = t.widget<LinearProgressIndicator>(
      find.byKey(const Key('send-progress')),
    );
    expect(bar.value, closeTo(0.30, 1e-9));
    b.sendDone[0].complete('');
    await t.pump();
    await t.pump();
    await unmount(t);
  });

  testWidgets('Clear empties the received list and leaves the files', (
    t,
  ) async {
    final b = HomeFake();
    await pump(t, b);
    final got = file('got.txt');
    b.live!.add(
      AdropEvent.fromJson({
        'kind': 'recv-file-done',
        'peer': 'pc',
        'file': 'got.txt',
        'path': got,
      }),
    );
    b.live!.add(
      AdropEvent.fromJson({
        'kind': 'recv-done',
        'file': 'clipboard',
        'peer': 'pc',
      }),
    );
    await t.pump();
    expect(find.text('got.txt'), findsOneWidget);
    expect(find.text('clipboard'), findsOneWidget);

    await t.tap(find.byKey(const Key('clear-history')));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('got.txt'), findsOneWidget, reason: 'Cancel keeps it');

    await t.tap(find.byKey(const Key('clear-history')));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Clear'));
    await t.pumpAndSettle();
    expect(find.text('got.txt'), findsNothing);
    expect(find.text('clipboard'), findsNothing);
    expect(find.text('Received'), findsNothing);
    expect(File(got).existsSync(), isTrue, reason: 'the file stays on disk');

    // The page built again, as after a resize or a return from another page,
    // and a poll of the daemon: the list stays empty.
    await t.pumpWidget(MaterialApp(home: HomePage(backend: b)));
    await t.pump(const Duration(seconds: 6));
    expect(find.text('got.txt'), findsNothing);
    expect(find.byKey(const Key('clear-history')), findsNothing);
    await unmount(t);
  });

  testWidgets('a failing event stream is retried once per failure', (t) async {
    final b = HomeFake(eventsFail: true);
    await pump(t, b);
    expect(b.subscribes, 1);
    await t.pump(const Duration(seconds: 3));
    expect(b.subscribes, 2);
    await t.pump(const Duration(seconds: 3));
    expect(b.subscribes, 3);

    await t.pumpWidget(const SizedBox());
    final atDispose = b.subscribes;
    await t.pump(const Duration(seconds: 10));
    expect(b.subscribes, atDispose, reason: 'no subscription after dispose');
  });

  testWidgets('Esc does not decline a pairing request', (t) async {
    final b = HomeFake();
    await pump(t, b);
    b.live!.add(pairRequest());
    await t.pumpAndSettle();
    expect(find.text('Pair with tablet?'), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Pair with tablet?'), findsOneWidget);
    expect(b.confirms, isEmpty);
    await unmount(t);
  });

  testWidgets('Esc still goes back from a page', (t) async {
    final b = HomeFake();
    await pump(t, b);
    final nav = t.state<NavigatorState>(find.byType(Navigator));
    nav.push(MaterialPageRoute<void>(builder: (_) => const Text('inner page')));
    await t.pumpAndSettle();
    expect(find.text('inner page'), findsOneWidget);

    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('inner page'), findsNothing);
    await unmount(t);
  });

  testWidgets('the Share action opens the Share page', (t) async {
    final b = HomeFake();
    await pump(t, b);
    final share = find.byWidgetPredicate(
      (w) => w is BrandIcon && w.kind == BrandKind.share,
    );
    expect(share, findsOneWidget);
    await t.tap(share);
    await t.pumpAndSettle();
    expect(find.byType(SharePage), findsOneWidget);
    expect(find.text('Version 0.3.1'), findsOneWidget);
    await unmount(t);
  });
}
