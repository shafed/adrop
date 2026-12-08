import 'dart:async';

import 'package:adrop_app/backend/backend.dart';
import 'package:adrop_app/backend/channel_backend.dart';
import 'package:adrop_app/backend/models.dart';
import 'package:adrop_app/l10n/app_localizations.dart';
import 'package:adrop_app/ui/devices.dart';
import 'package:adrop_app/ui/home.dart';
import 'package:adrop_app/ui/pair.dart';
import 'package:adrop_app/ui/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'home_test.dart';

/// The Devices and Pair pages' backend: one paired device, a pairing
/// session whose lines the test pushes.
class PagesFake implements Backend {
  final lines = StreamController<String>();

  @override
  Future<List<Device>> devices() async => [Device('pc', 'f' * 64, '')];
  @override
  Future<Status> status() async => Status.fromJson({'name': 'phone'});
  @override
  PairSession showPairing() => _Session(lines);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Session implements PairSession {
  _Session(this._c);
  final StreamController<String> _c;
  @override
  Stream<String> get lines => _c.stream;
  @override
  void close() => _c.close();
}

class QueuedHome extends HomeFake {
  @override
  Future<List<QueueItem>> queue() async => [QueueItem('1', 'pc', 'x', 'r', 1)];
}

void main() {
  Widget app(Locale locale, Widget home) => MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  );

  /// Lets the backend answer; pumpAndSettle would wait for good on the
  /// spinners.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  /// Ends the home page's timers.
  Future<void> leave(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 10));
  }

  group('Home', () {
    testWidgets('in Russian', (t) async {
      await t.pumpWidget(
        app(const Locale('ru'), HomePage(backend: HomeFake())),
      );
      await settle(t);
      expect(t.takeException(), isNull);
      for (final s in [
        'Куда отправить',
        'Прикрепить',
        'Файлы',
        'Папка',
        'Буфер обмена',
        'Отправить буфер обмена → pc',
        'Перетащите файлы сюда',
      ]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      for (final s in ['Send to', 'Attach', 'Files', 'Send clipboard → pc']) {
        expect(find.text(s), findsNothing, reason: s);
      }
      await leave(t);
    });

    testWidgets('in English', (t) async {
      await t.pumpWidget(
        app(const Locale('en'), HomePage(backend: HomeFake())),
      );
      await settle(t);
      for (final s in ['Send to', 'Attach', 'Files', 'Send clipboard → pc']) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.text('Куда отправить'), findsNothing);
      await leave(t);
    });

    // Every action: the Russian captions do not fit, the icons do.
    testWidgets('the Russian bar fits a 700 px window', (t) async {
      t.view.physicalSize = const Size(700, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        app(const Locale('ru'), HomePage(backend: QueuedHome())),
      );
      await settle(t);
      expect(t.takeException(), isNull);
      expect(find.byTooltip('Ожидают отправки'), findsOneWidget);
      expect(find.byTooltip('Настройки'), findsOneWidget);
      await leave(t);
    });

    testWidgets('the send button in Russian', (t) async {
      final b = HomeFake();
      await t.pumpWidget(app(const Locale('ru'), HomePage(backend: b)));
      await settle(t);
      await t.enterText(find.byType(TextField), 'привет');
      await t.pump();
      expect(find.text('Отправить текст → pc'), findsOneWidget);
      await leave(t);
    });
  });

  testWidgets('Devices in Russian', (t) async {
    await t.pumpWidget(
      app(const Locale('ru'), DevicesPage(backend: PagesFake())),
    );
    await settle(t);
    expect(t.takeException(), isNull);
    for (final s in [
      'Устройства',
      'Это устройство',
      'Сопряжённые',
      'Переименовать',
      'Отозвать',
    ]) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('Подробности'), findsNWidgets(2));
    expect(find.text('Rename'), findsNothing);
  });

  testWidgets('Pair in Russian, the page\'s own lines and the backend\'s', (
    t,
  ) async {
    final b = PagesFake();
    await t.pumpWidget(app(const Locale('ru'), PairPage(backend: b)));
    await settle(t);
    expect(find.text('Подготовка кода сопряжения…'), findsOneWidget);
    expect(find.text('Код другого устройства'), findsOneWidget);

    b.lines.add('adrop://pair?d=x');
    await settle(t);
    expect(
      find.text('Отсканируйте этот QR устройством, которое хотите сопрячь.'),
      findsOneWidget,
    );

    // A line of the daemon passes as it is; its "Waiting" shows the row.
    b.lines.add('Waiting…');
    await settle(t);
    expect(find.text('Ожидание…'), findsOneWidget);
    expect(find.text('Pair a device'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  group('Settings on the phone in Russian', () {
    const core = MethodChannel('adrop/core');
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => m.setMockMethodCallHandler(core, null));

    testWidgets('titles and switches', (t) async {
      m.setMockMethodCallHandler(core, (call) async {
        if (call.method == 'getSetting') return false;
        return null;
      });
      await t.pumpWidget(
        app(const Locale('ru'), SettingsPage(backend: ChannelBackend())),
      );
      await settle(t);
      expect(t.takeException(), isNull);
      for (final s in [
        'Настройки',
        'Проверить обновления',
        'Принимать при закрытом приложении',
        'Сопряжение по коду',
        'За пределами этой сети',
      ]) {
        expect(find.text(s), findsOneWidget, reason: s);
      }
      expect(find.text('Pair by code'), findsNothing);
    });
  });
}
