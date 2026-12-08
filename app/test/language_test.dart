import 'dart:io';

import 'package:adrop_app/l10n/l10n.dart';
import 'package:adrop_app/l10n/language.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeStore implements LanguageStore {
  FakeStore({this.stored = '', this.appliesItself = false});

  String? stored;
  final saved = <String>[];

  @override
  final bool appliesItself;

  @override
  Future<String?> load() async => stored;

  @override
  Future<void> save(String code) async => saved.add(code);
}

void main() {
  test('a stored value or locale list becomes en, ru or the system', () {
    expect(normalize('ru\n'), 'ru');
    expect(normalize('ru-RU,en-US'), 'ru');
    expect(normalize('en_GB'), 'en');
    expect(normalize(''), '');
    expect(normalize('de-DE,ru'), '');
  });

  test(
    'the window keeps its choice in a file; the system choice removes it',
    () async {
      final dir = await Directory.systemTemp.createTemp('adrop-lang');
      addTearDown(() => dir.delete(recursive: true));
      final s = FileLanguageStore('${dir.path}/sub/window-language');
      expect(await s.load(), '');
      await s.save('ru');
      expect(await File(s.path).readAsString(), 'ru\n');
      expect(await FileLanguageStore(s.path).load(), 'ru');
      await s.save('');
      expect(File(s.path).existsSync(), isFalse);
      expect(await s.load(), '');
    },
  );

  test('the app sets the locale only where the system does not', () async {
    final pc = LanguageController(FakeStore(stored: 'ru'));
    await pc.load();
    expect(pc.appCode, 'ru');
    await pc.choose('');
    expect(pc.appCode, isNull);

    final phone = LanguageController(
      FakeStore(stored: 'ru', appliesItself: true),
    );
    await phone.load();
    expect(phone.value, 'ru');
    expect(phone.appCode, isNull, reason: 'Android applies it itself');
  });

  test('a device that cannot choose has no value', () async {
    final c = LanguageController(FakeStore(stored: null, appliesItself: true));
    await c.load();
    expect(c.value, isNull);
  });

  test('texts without a context follow the chosen language', () async {
    final before = language.store;
    addTearDown(() async {
      language.store = before;
      language.value = null;
    });
    language.store = FakeStore(stored: 'ru');
    await language.load();
    expect(systemL10n().localeName, 'ru');
    await language.choose('en');
    expect(systemL10n().localeName, 'en');
  });
}
