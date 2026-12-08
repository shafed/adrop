import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/channel_backend.dart';
import 'package:adrop_app/l10n/app_localizations.dart';
import 'package:adrop_app/release.dart';
import 'package:adrop_app/ui/share.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The PC's backend: only the version is asked for.
class PcFake implements Backend {
  PcFake({this.fail = false});
  final bool fail;

  @override
  Future<String> version() async => fail
      ? throw BackendException('The adrop daemon is not running.')
      : '0.3.1';

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _core = MethodChannel('adrop/core');

void main() {
  late List<String> clipboard;
  late List<MethodCall> calls; // the phone's channel
  late Future<Object?> Function(MethodCall) answer;

  setUp(() {
    clipboard = [];
    calls = [];
    answer = (call) async => call.method == 'version' ? '0.3.1' : null;
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    m.setMockMethodCallHandler(_core, (call) {
      calls.add(call);
      return answer(call);
    });
  });

  tearDown(() {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(SystemChannels.platform, null);
    m.setMockMethodCallHandler(_core, null);
  });

  Future<void> pump(
    WidgetTester t,
    Backend b, {
    Future<bool> Function(String)? openPage,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: openPage == null
            ? SharePage(backend: b)
            : SharePage(backend: b, openPage: openPage),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String key) async {
    await t.ensureVisible(find.byKey(Key(key)));
    await t.tap(find.byKey(Key(key)));
    await t.pumpAndSettle();
  }

  group('PC', () {
    testWidgets('shows the daemon version and the PC rows only', (t) async {
      await pump(t, PcFake());
      expect(find.text('Version 0.3.1'), findsOneWidget);
      expect(find.byKey(const Key('share-copy')), findsOneWidget);
      expect(find.byKey(const Key('share-qr')), findsOneWidget);
      expect(find.byKey(const Key('share-open')), findsOneWidget);
      expect(find.byKey(const Key('share-link')), findsNothing);
      expect(find.byKey(const Key('share-apk')), findsNothing);
    });

    testWidgets('no daemon: no version, the page still works', (t) async {
      await pump(t, PcFake(fail: true));
      expect(find.byKey(const Key('share-version')), findsNothing);
      await tap(t, 'share-copy');
      expect(clipboard, [releasePage]);
    });

    testWidgets('copy puts the release page on the clipboard', (t) async {
      await pump(t, PcFake());
      await tap(t, 'share-copy');
      expect(clipboard, [releasePage]);
      expect(find.text('Copied'), findsOneWidget);
    });

    testWidgets('the QR dialog carries the release page', (t) async {
      await pump(t, PcFake());
      await tap(t, 'share-qr');
      expect(find.byKey(const Key('share-qr-dialog')), findsOneWidget);
      expect(
        t.widget<SelectableText>(find.byKey(const Key('share-qr-link'))).data,
        releasePage,
      );
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('share-qr-dialog')), findsNothing);
    });

    testWidgets('open page opens the release page', (t) async {
      final opened = <String>[];
      await pump(
        t,
        PcFake(),
        openPage: (url) async {
          opened.add(url);
          return true;
        },
      );
      await tap(t, 'share-open');
      expect(opened, [releasePage]);
      expect(find.byKey(const Key('share-open-error')), findsNothing);
    });

    testWidgets('a browser that does not open: a message and the URL', (
      t,
    ) async {
      await pump(t, PcFake(), openPage: (_) async => false);
      await tap(t, 'share-open');
      expect(find.byKey(const Key('share-open-error')), findsOneWidget);
      expect(
        t.widget<SelectableText>(find.byKey(const Key('share-open-url'))).data,
        releasePage,
      );
    });
  });

  group('phone', () {
    testWidgets('shows the APK version and the phone rows only', (t) async {
      await pump(t, ChannelBackend());
      expect(calls.map((c) => c.method), ['version']);
      expect(find.text('Version 0.3.1'), findsOneWidget);
      expect(find.byKey(const Key('share-link')), findsOneWidget);
      expect(find.byKey(const Key('share-apk')), findsOneWidget);
      expect(find.byKey(const Key('share-open')), findsNothing);
    });

    testWidgets('copy puts the APK link on the clipboard', (t) async {
      await pump(t, ChannelBackend());
      await tap(t, 'share-copy');
      expect(clipboard, [apkLink]);
      expect(find.text('Copied'), findsOneWidget);
    });

    testWidgets('share link hands the text and APK link to shareLink', (
      t,
    ) async {
      await pump(t, ChannelBackend());
      await tap(t, 'share-link');
      final c = calls.last;
      expect(c.method, 'shareLink');
      final en = lookupAppLocalizations(const Locale('en'));
      expect(c.arguments, '${en.shareText}\n$apkLink');
    });

    testWidgets('send the app file calls shareApk', (t) async {
      await pump(t, ChannelBackend());
      await tap(t, 'share-apk');
      expect(calls.map((c) => c.method), ['version', 'shareApk']);
      expect(find.byKey(const Key('share-apk-error')), findsNothing);
    });

    testWidgets('a failed APK share is shown under its row', (t) async {
      answer = (call) async => switch (call.method) {
        'version' => '0.3.1',
        'shareApk' => throw PlatformException(
          code: 'share-copy',
          message: 'No space left on device',
        ),
        _ => null,
      };
      await pump(t, ChannelBackend());
      await tap(t, 'share-apk');
      expect(
        t.widget<Text>(find.byKey(const Key('share-apk-error'))).data,
        'Could not copy the app file: No space left on device',
      );
      // A new attempt clears it; this one goes through.
      answer = (call) async => null;
      await tap(t, 'share-apk');
      expect(find.byKey(const Key('share-apk-error')), findsNothing);
    });

    testWidgets('no app to share with is said under Share link', (t) async {
      answer = (call) async => switch (call.method) {
        'version' => '0.3.1',
        'shareLink' => throw PlatformException(code: 'share-none'),
        _ => null,
      };
      await pump(t, ChannelBackend());
      await tap(t, 'share-link');
      expect(
        t.widget<Text>(find.byKey(const Key('share-link-error'))).data,
        'No app on this phone can take it.',
      );
    });

    testWidgets('the QR dialog carries the release page, not the APK', (
      t,
    ) async {
      await pump(t, ChannelBackend());
      await tap(t, 'share-qr');
      expect(
        t.widget<SelectableText>(find.byKey(const Key('share-qr-link'))).data,
        releasePage,
      );
    });
  });
}
