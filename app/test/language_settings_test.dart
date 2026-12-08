import 'dart:async';

import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/models.dart';
import 'package:adrop_app/l10n/l10n.dart';
import 'package:adrop_app/l10n/language.dart';
import 'package:adrop_app/ui/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'language_test.dart' show FakeStore;

/// The PC's backend as Settings sees it: an update check that never ends.
class PcFake implements Backend {
  @override
  Future<UpdateInfo> updateCheck() => Completer<UpdateInfo>().future;

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  /// Settings in an app that takes its locale from [language], as AdropApp.
  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(
      ValueListenableBuilder(
        valueListenable: language,
        builder: (_, _, _) => MaterialApp(
          locale: switch (language.appCode) {
            final code? => Locale(code),
            null => null,
          },
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SettingsPage(backend: PcFake()),
        ),
      ),
    );
    await t.pump();
  }

  late LanguageStore before;
  setUp(() => before = language.store);
  tearDown(() {
    language.store = before;
    language.value = null;
  });

  testWidgets('choosing Russian turns the app Russian and is kept', (t) async {
    final store = FakeStore();
    language.store = store;
    await language.load();
    await open(t);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('System'), findsOneWidget);

    await t.tap(find.byKey(const Key('language')));
    await t.pumpAndSettle();
    await t.tap(find.text('Русский').last);
    await t.pumpAndSettle();
    expect(store.saved, ['ru']);
    expect(find.text('Настройки'), findsOneWidget);
    expect(find.text('Язык'), findsOneWidget);

    await t.tap(find.byKey(const Key('language')));
    await t.pumpAndSettle();
    await t.tap(find.text('Как в системе').last);
    await t.pumpAndSettle();
    expect(store.saved, ['ru', '']);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('no Language row where the device cannot choose', (t) async {
    language.store = FakeStore(stored: null, appliesItself: true);
    await language.load();
    await open(t);
    expect(find.byKey(const Key('language')), findsNothing);
  });
}
