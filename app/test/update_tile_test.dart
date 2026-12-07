import 'dart:async';

import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/models.dart';
import 'package:adrop_app/ui/update_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A Backend whose update calls the test answers through completers.
class FakeBackend implements Backend {
  Completer<UpdateInfo> check = Completer();
  Completer<void> install = Completer();
  int checks = 0, installs = 0;

  @override
  Future<UpdateInfo> updateCheck() {
    checks++;
    return check.future;
  }

  @override
  Future<void> updateInstall() {
    installs++;
    return install.future;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

UpdateInfo info({bool newer = true, bool installable = true}) => UpdateInfo(
  '0.1.0',
  newer ? '0.2.0' : '0.1.0',
  newer,
  installable,
  'https://example.invalid/releases/latest',
);

void main() {
  late FakeBackend b;
  late List<String> opened;
  late bool openWorks;

  setUp(() {
    opened = [];
    openWorks = true;
  });

  // The fake is made inside the test: its completers must belong to the
  // test's fake-async zone, or pump() does not run their callbacks.
  Future<void> pump(WidgetTester t) {
    b = FakeBackend();
    return t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: UpdateTile(
            backend: b,
            openPage: (url) async {
              opened.add(url);
              return openWorks;
            },
          ),
        ),
      ),
    );
  }

  String? status(WidgetTester t) {
    final f = find.byKey(const Key('update-status'));
    return f.evaluate().isEmpty ? null : t.widget<Text>(f).data;
  }

  bool busy(WidgetTester t) =>
      find.byType(CircularProgressIndicator).evaluate().isNotEmpty;

  testWidgets('idle: offers the check, goes nowhere by itself', (t) async {
    await pump(t);
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Check for updates'), findsOneWidget);
    expect(status(t), isNull);
    expect(b.checks, 0);
  });

  testWidgets('checking: busy and disabled until the answer', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    await t.pump();
    expect(status(t), 'Checking…');
    expect(busy(t), isTrue);
    await t.tap(find.byKey(const Key('update')));
    await t.pump();
    expect(b.checks, 1, reason: 'a second tap while checking is ignored');
  });

  testWidgets('up to date: says so, a tap checks again', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info(newer: false));
    await t.pump();
    expect(status(t), 'Up to date (0.1.0).');
    expect(busy(t), isFalse);
    expect(find.text('Check for updates'), findsOneWidget);
    b.check = Completer();
    await t.tap(find.text('Check for updates'));
    expect(b.checks, 2);
  });

  testWidgets('newer and installable: the row installs it', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info());
    await t.pump();
    expect(find.text('Install 0.2.0'), findsOneWidget);
    expect(status(t), 'Version 0.2.0 is out; this is 0.1.0.');
    expect(b.installs, 0, reason: 'a check never installs by itself');
  });

  testWidgets('downloading: busy until the install answers', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info());
    await t.pump();
    await t.tap(find.text('Install 0.2.0'));
    await t.pump();
    expect(b.installs, 1);
    expect(status(t), 'Downloading 0.2.0…');
    expect(busy(t), isTrue);
    b.install.complete();
    await t.pump();
    expect(status(t), 'Installing 0.2.0…');
    expect(busy(t), isFalse);
  });

  testWidgets('newer, link only: opens the release page', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info(installable: false));
    await t.pump();
    expect(find.text('Open the page of 0.2.0'), findsOneWidget);
    await t.tap(find.text('Open the page of 0.2.0'));
    await t.pump();
    expect(opened, ['https://example.invalid/releases/latest']);
    expect(b.installs, 0);
    expect(status(t), 'Version 0.2.0: download it from the page that opened.');
    expect(find.byKey(const Key('update-url')), findsNothing);
  });

  testWidgets('link only, no browser: the address to copy', (t) async {
    openWorks = false;
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info(installable: false));
    await t.pump();
    await t.tap(find.text('Open the page of 0.2.0'));
    await t.pump();
    expect(status(t), 'Version 0.2.0: download it from this page:');
    final url = t.widget<SelectableText>(find.byKey(const Key('update-url')));
    expect(url.data, 'https://example.invalid/releases/latest');
  });

  testWidgets('check error: shown, the row checks again', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.completeError(BackendException('The adrop daemon is not running.'));
    await t.pump();
    expect(status(t), 'Update failed: The adrop daemon is not running.');
    expect(busy(t), isFalse);
    expect(find.text('Check for updates'), findsOneWidget);
  });

  testWidgets('install error: shown, the row installs again', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info());
    await t.pump();
    await t.tap(find.text('Install 0.2.0'));
    b.install.completeError(BackendException('update: sha256 mismatch'));
    await t.pump();
    expect(status(t), 'Update failed: update: sha256 mismatch');
    expect(find.text('Install 0.2.0'), findsOneWidget);
    b.install = Completer();
    await t.tap(find.text('Install 0.2.0'));
    expect(b.installs, 2);
  });

  testWidgets('install not allowed yet: says what to do', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info());
    await t.pump();
    await t.tap(find.text('Install 0.2.0'));
    b.install.completeError(
      BackendException('not allowed', code: 'install-permission'),
    );
    await t.pump();
    expect(
      status(t),
      'Allow adrop to install apps in the settings that opened, then tap again.',
    );
  });

  testWidgets('install cancelled: says so', (t) async {
    await pump(t);
    await t.tap(find.text('Check for updates'));
    b.check.complete(info());
    await t.pump();
    await t.tap(find.text('Install 0.2.0'));
    b.install.completeError(
      BackendException('cancelled', code: 'update-cancelled'),
    );
    await t.pump();
    expect(status(t), 'The install was cancelled.');
  });
}
