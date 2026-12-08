import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where the chosen language is kept. A code is 'en' or 'ru'; '' follows
/// the system.
abstract class LanguageStore {
  /// The chosen code, or null where this device cannot choose (Android
  /// before 13 has no per-app language).
  Future<String?> load();

  Future<void> save(String code);

  /// Whether the system applies the choice itself (Android's per-app
  /// language), so the app keeps following the system's locales.
  bool get appliesItself;

  static LanguageStore forPlatform() =>
      Platform.isAndroid ? AndroidLanguageStore() : FileLanguageStore();
}

/// The window on the PC: a file next to the daemon's config, so the choice
/// is the window's and outlives it.
class FileLanguageStore implements LanguageStore {
  FileLanguageStore([String? path]) : path = path ?? defaultPath();

  final String path;

  /// `window-language` in the daemon's config directory: ADROP_CONFIG_DIR,
  /// else %AppData%\adrop on Windows, else $XDG_CONFIG_HOME/adrop or
  /// ~/.config/adrop (internal/config Dir).
  static String defaultPath() {
    final env = Platform.environment;
    final String dir;
    if ((env['ADROP_CONFIG_DIR'] ?? '').isNotEmpty) {
      dir = env['ADROP_CONFIG_DIR']!;
    } else if (Platform.isWindows) {
      return '${env['APPDATA'] ?? ''}\\adrop\\window-language';
    } else if ((env['XDG_CONFIG_HOME'] ?? '').isNotEmpty) {
      dir = '${env['XDG_CONFIG_HOME']}/adrop';
    } else {
      dir = '${env['HOME'] ?? ''}/.config/adrop';
    }
    return '$dir${Platform.pathSeparator}window-language';
  }

  @override
  bool get appliesItself => false;

  @override
  Future<String?> load() async {
    try {
      return normalize(await File(path).readAsString());
    } on FileSystemException {
      return '';
    }
  }

  @override
  Future<void> save(String code) async {
    final f = File(path);
    if (code.isEmpty) {
      if (await f.exists()) await f.delete();
      return;
    }
    await f.parent.create(recursive: true);
    await f.writeAsString('$code\n');
  }
}

/// The phone: Android's own per-app language (LocaleManager), the same one
/// Settings → Apps → adrop → Language shows.
class AndroidLanguageStore implements LanguageStore {
  static const _calls = MethodChannel('adrop/core');

  @override
  bool get appliesItself => true;

  @override
  Future<String?> load() async {
    final tags = await _calls.invokeMethod<String>('appLanguage');
    return tags == null ? null : normalize(tags);
  }

  @override
  Future<void> save(String code) =>
      _calls.invokeMethod<void>('setAppLanguage', code);
}

/// The language code of a stored value or a locale list ("ru-RU,en"):
/// 'en' or 'ru' when the first one is either, else '' (the system).
String normalize(String raw) {
  final first = raw.trim().split(',').first.trim();
  final code = first.split(RegExp('[-_]')).first.toLowerCase();
  return const {'en', 'ru'}.contains(code) ? code : '';
}

/// The chosen language, for the app and its Settings. null until loaded or
/// where the device cannot choose.
class LanguageController extends ValueNotifier<String?> {
  LanguageController(this.store) : super(null);

  LanguageStore store;

  /// Reads the stored choice; a store that fails leaves the system's.
  Future<void> load() async {
    try {
      value = await store.load();
    } catch (_) {
      value = null;
    }
  }

  Future<void> choose(String code) async {
    await store.save(code);
    value = code;
  }

  /// The locale MaterialApp is given: the choice where the app applies it,
  /// else null (the system's, which on Android already holds the choice).
  String? get appCode =>
      store.appliesItself || (value ?? '').isEmpty ? null : value;
}

/// The app's language choice.
final language = LanguageController(LanguageStore.forPlatform());
