import 'package:flutter/material.dart';

import 'backend/backend.dart';
import 'l10n/l10n.dart';
import 'l10n/language.dart';
import 'ui/home.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Before the first frame, so the window does not open in the other
  // language for a moment.
  await language.load();
  runApp(AdropApp(backend: Backend()));
}

class AdropApp extends StatelessWidget {
  const AdropApp({super.key, required this.backend});

  final Backend backend;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: language,
      builder: (context, _, _) => MaterialApp(
        title: 'adrop',
        locale: switch (language.appCode) {
          final code? => Locale(code),
          null => null,
        },
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: AdropTheme.build(Brightness.light),
        darkTheme: AdropTheme.build(Brightness.dark),
        home: HomePage(backend: backend),
      ),
    );
  }
}
