import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';

import 'app_localizations.dart';
import 'language.dart';

export 'app_localizations.dart';

extension L10n on BuildContext {
  /// The texts in the app's language; English for a widget shown without
  /// the app's delegates (tests that pump a page alone).
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      lookupAppLocalizations(const Locale('en'));
}

/// The texts in the app's language, for code with no BuildContext (the
/// backends' errors): the chosen one, else the system's, resolved the way
/// MaterialApp resolves its locale.
AppLocalizations systemL10n() =>
    lookupAppLocalizations(switch (language.appCode) {
      final code? => Locale(code),
      null => basicLocaleListResolution(
        PlatformDispatcher.instance.locales,
        AppLocalizations.supportedLocales,
      ),
    });
