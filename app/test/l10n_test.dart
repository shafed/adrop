import 'dart:convert';
import 'dart:io';

import 'package:adrop_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every text of the app is in both languages, with the same placeholders.
void main() {
  Map<String, dynamic> arb(String name) =>
      jsonDecode(File('lib/l10n/$name').readAsStringSync())
          as Map<String, dynamic>;

  final en = arb('app_en.arb');
  final ru = arb('app_ru.arb');

  Iterable<String> keys(Map<String, dynamic> m) =>
      m.keys.where((k) => !k.startsWith('@'));

  /// The placeholders a message uses: {name}, and {name, plural, …} of an
  /// ICU message; not the bodies of its branches (one{…}, =0{…}).
  Set<String> placeholders(String message) =>
      RegExp(r'(?<![A-Za-z0-9=])\{\s*([A-Za-z_]\w*)\s*[,}]')
          .allMatches(message)
          .map((m) => m.group(1)!)
          .toSet();

  test('both files have the same keys', () {
    expect(keys(en).toSet(), keys(ru).toSet());
    expect(keys(en), isNotEmpty);
  });

  test('no message is empty', () {
    for (final m in [en, ru]) {
      for (final k in keys(m)) {
        expect(
          m[k],
          isA<String>().having((s) => s.trim(), 'text', isNotEmpty),
          reason: '${m['@@locale']}: $k',
        );
      }
    }
  });

  test('a message has the same placeholders in both languages', () {
    for (final k in keys(en)) {
      if (!ru.containsKey(k)) continue;
      expect(
        placeholders(ru[k] as String),
        placeholders(en[k] as String),
        reason: k,
      );
    }
  });

  test('counts: "item(s)" in English, the plural forms in Russian', () {
    final e = lookupAppLocalizations(const Locale('en'));
    final r = lookupAppLocalizations(const Locale('ru'));
    expect(e.sendItems(3), 'Send 3 item(s)');
    expect(e.sentItems(1, 'pc'), 'Sent 1 item(s) to pc');
    expect(e.sendingItems(1, 'pc'), 'Sending 1 item(s) to pc…');
    expect(r.sendItems(1), 'Отправить 1 элемент');
    expect(r.sendItems(3), 'Отправить 3 элемента');
    expect(r.sendItems(5), 'Отправить 5 элементов');
    expect(r.sendItems(21), 'Отправить 21 элемент');
    expect(r.sentItems(2, 'pc'), 'Отправлено 2 элемента на pc');
    expect(r.sendingItems(1, 'pc'), 'Отправка 1 элемента на pc…');
    expect(r.receivingFiles(11, 'pc'), 'Приём от pc: 11 файлов');
  });

  test('the placeholders of the English messages are declared', () {
    for (final k in keys(en)) {
      final used = placeholders(en[k] as String);
      final meta = en['@$k'] as Map<String, dynamic>?;
      final declared =
          (meta?['placeholders'] as Map<String, dynamic>?)?.keys.toSet() ??
          <String>{};
      expect(declared, used, reason: k);
    }
  });
}
